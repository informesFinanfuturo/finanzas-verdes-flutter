import 'dart:async';
import 'dart:convert';

import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:flutter/material.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as raw;
import 'session_tabs.dart';
import 'session_tabs_native.dart' if (dart.library.js_interop) 'session_tabs_web.dart';

class SessionFailure implements Exception {
  final String message;
  const SessionFailure(this.message);
  @override
  String toString() => message;
}

/// JWT contents are used only for UI timing and to prevent replay under another
/// identity. The API always verifies the signature and permissions itself.
class SessionIdentity {
  final String userId, roleId, roleName, email, version;
  final DateTime expiresAt, issuedAt;
  final bool mfaEnabled;
  SessionIdentity._(this.userId, this.roleId, this.roleName, this.email,
      this.version, this.expiresAt, this.issuedAt, this.mfaEnabled);

  static SessionIdentity? parse(String token, Map user) {
    try {
      final parts = token.split('.');
      if (parts.length != 3) return null;
      final claims = jsonDecode(utf8.decode(base64Url.decode(
          base64Url.normalize(parts[1])))) as Map;
      final id = '${claims['id_usuario']}';
      final role = '${claims['id_rol']}';
      final name = '${claims['nombre_rol']}'.trim().toLowerCase();
      final userRole = user['rol'];
      final email = '${user['email'] ?? ''}'.trim();
      final version = '${claims['token_version'] ?? 0}';
      if (int.tryParse(id) == null || int.parse(id) <= 0 ||
          int.tryParse(role) == null || int.parse(role) <= 0 ||
          int.tryParse(version) == null || int.parse(version) < 0 ||
          id != '${user['id_usuario']}' || userRole is! Map ||
          role != '${userRole['id_rol']}' ||
          name != '${userRole['nombre_rol']}'.trim().toLowerCase() ||
          email.isEmpty || claims['exp'] is! int || claims['iat'] is! int) return null;
      final exp = DateTime.fromMillisecondsSinceEpoch((claims['exp'] as int) * 1000, isUtc: true);
      final iat = DateTime.fromMillisecondsSinceEpoch((claims['iat'] as int) * 1000, isUtc: true);
      if (!exp.isAfter(iat)) return null;
      return SessionIdentity._(id, role, name, email, version, exp, iat, user['mfa_enabled'] == true || claims['mfa_verified'] == true);
    } catch (_) { return null; }
  }

  bool sameAccount(SessionIdentity other) => userId == other.userId &&
      roleId == other.roleId && roleName == other.roleName &&
      email == other.email && version == other.version;
}

final fvSession = SessionManager(tabs: createSessionTabs());

class SessionManager extends ChangeNotifier {
  final Duration reauthenticationWait;
  final DateTime Function() _now;
  final raw.Client Function() _transport;
  final Future<void> Function(String) _persistToken;
  final Uri Function() _loginUri;
  final SessionTabs _tabs;
  bool _authTransition = false;
  bool _logoutAfterTransition = false;
  bool browserSessionChanged = false;
  VoidCallback? onStaleExit;

  SessionManager({this.reauthenticationWait = const Duration(minutes: 2),
    DateTime Function()? clock, raw.Client Function()? transport,
    Future<void> Function(String)? persistToken, Uri Function()? loginUri, SessionTabs? tabs})
    : _tabs = tabs ?? const LocalSessionTabs(),
      _now = clock ?? DateTime.now,
      _transport = transport ?? raw.Client.new,
      _persistToken = persistToken ?? ((token) => GetStorage().write('token', token)),
      _loginUri = loginUri ?? (() => Uri.parse('${Global.baseUrl}login/login'));

  SessionIdentity? identity;
  String? _token;
  final Set<String> _knownTokens = {};
  Timer? _timer;
  Completer<bool>? _gate;
  bool _warningDismissed = false;
  bool warning = false;
  bool locked = false;
  bool verifying = false;
  bool mfaRequired = false;
  String? error;
  int generation = 0;
  VoidCallback? onLogout;
  String? get token => _token;
  bool get active => identity != null && _token != null;

  /// Serialize login, password changes, renewals and logout across updated tabs.
  Future<T> authTransition<T>(Future<T> Function() operation) async {
    if (_authTransition) throw const SessionTabsBusy();
    _authTransition = true;
    try { return await _tabs.exclusive(operation); }
    finally {
      _authTransition = false;
      if (_logoutAfterTransition) {
        _logoutAfterTransition = false;
        onLogout?.call();
      }
    }
  }

  void publishTabToken(String? value) {
    if (!_tabs.enabled) return;
    final marker = sessionTabMarker(value);
    if (marker == null) throw const SessionFailure('No se pudo identificar la sesión web. Inicia sesión nuevamente.');
    _tabs.writeMarker(marker);
  }

  bool checkTab(String? value) {
    if (browserSessionChanged) return false;
    if (!_tabs.enabled) return true;
    try {
      if (sessionMarkerMatches(_tabs.readMarker(), value)) return true;
    } catch (_) { /* An unavailable shared marker must not authorize replay. */ }
    holdBrowserSession();
    return false;
  }

  void holdBrowserSession() {
    if (browserSessionChanged) return;
    browserSessionChanged = true;
    generation++;
    _timer?.cancel();
    _timer = null;
    final gate = _gate;
    _gate = null;
    if (gate != null && !gate.isCompleted) gate.complete(false);
    locked = true;
    warning = verifying = false;
    error = 'La sesión de esta pestaña cambió. No se reenviarán operaciones pendientes.';
    FocusManager.instance.primaryFocus?.unfocus();
    notifyListeners();
  }

  void leaveStaleTab() {
    if (!browserSessionChanged) return;
    end();
    // Never clear shared GetStorage or revoke another browser session here.
    onStaleExit?.call();
  }

  bool expiredAt(DateTime now) => identity != null && !now.isBefore(identity!.expiresAt);

  void initialize() {
    final box = GetStorage();
    final user = box.read('user');
    final token = box.read('token');
    if (!checkTab(token is String ? token : null)) return;
    if (user is Map && token is String && box.read('must_change_password') != true) {
      try { start(user, token); } catch (_) { end(); }
    }
  }

  void start(Map user, String token) {
    end(notify: false);
    final parsed = SessionIdentity.parse(token, user);
    if (parsed == null) throw const SessionFailure('La sesión no es válida. Inicia sesión nuevamente.');
    identity = parsed;
    _token = token;
    _knownTokens.add(token);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => tick());
    tick();
    notifyListeners();
  }

  void end({bool notify = true}) {
    generation++;
    _timer?.cancel();
    _timer = null;
    final pending = _gate;
    _gate = null;
    if (pending != null && !pending.isCompleted) pending.complete(false);
    _knownTokens.clear();
    _token = null;
    identity = null;
    locked = warning = verifying = _warningDismissed = browserSessionChanged = false;
    mfaRequired = false;
    error = null;
    if (notify) notifyListeners();
  }

  void tick() {
    final current = identity;
    if (current == null || !checkTab(_token)) return;
    final now = _now().toUtc();
    if (expiredAt(now)) { lock(); return; }
    final shortTest = current.expiresAt.difference(current.issuedAt).inSeconds <= 300;
    final warn = !_warningDismissed && !locked &&
        current.expiresAt.difference(now) <= Duration(seconds: shortTest ? 30 : 300);
    if (warn != warning) { warning = warn; notifyListeners(); }
  }

  void dismissWarning() {
    _warningDismissed = true;
    warning = false;
    notifyListeners();
  }

  void lock() {
    if (!active || locked || !checkTab(_token)) return;
    locked = true;
    mfaRequired = identity?.mfaEnabled == true;
    warning = false;
    error = null;
    _gate = Completer<bool>();
    FocusManager.instance.primaryFocus?.unfocus();
    notifyListeners();
  }

  bool ownsToken(String token) => active && _knownTokens.contains(token);

  // Password changes already hold the authentication transition lock. Waiting
  // for a renewal under that same lock would block the renewal itself.
  String authorizeWithoutRenewal(String requested) {
    if (!checkTab(_token) || !ownsToken(requested)) throw const SessionFailure('La sesión cambió. No se envió la operación.');
    if (locked || expiredAt(_now().toUtc())) {
      lock();
      throw const SessionFailure('Valida tu sesión antes de cambiar la contraseña.');
    }
    return _token!;
  }

  Future<String> authorize(String requested, {bool serverRejected = false}) async {
    if (!checkTab(_token) || !ownsToken(requested)) throw const SessionFailure('La sesión cambió. No se envió la operación.');
    final epoch = generation;
    // If another request renewed the same session, use the new token.
    if ((serverRejected && requested == _token) || expiredAt(_now().toUtc())) lock();
    final gate = _gate;
    if (locked) {
      if (gate == null) throw const SessionFailure('La sesión está bloqueada. No se envió la operación.');
      try {
        if (!await gate.future.timeout(reauthenticationWait)) {
          throw const SessionFailure('La operación quedó sin guardar.');
        }
      } on TimeoutException {
        // End only this pending operation. The shield remains locked, and a
        // later login must not silently replay this cancelled request.
        const message = 'Se agotó la espera de renovación. Valida tu identidad y vuelve a guardar los cambios pendientes.';
        if (generation == epoch && locked && identical(_gate, gate)) {
          error = message;
          notifyListeners();
        }
        throw const SessionFailure(message);
      }
    }
    if (generation != epoch || !active || !checkTab(_token) || !ownsToken(requested)) {
      throw const SessionFailure('La sesión cambió. No se envió la operación.');
    }
    return _token!;
  }

  Future<bool> reauthenticate(String password, {String? mfaCode}) async {
    if (!locked || verifying || browserSessionChanged) return false;
    try { return await authTransition(() => _reauthenticate(password, mfaCode)); }
    on SessionTabsBusy catch (e) { error = e.toString(); notifyListeners(); return false; }
    catch (_) { error = 'No fue posible coordinar la renovación. Intenta nuevamente.'; notifyListeners(); return false; }
  }

  Future<bool> _reauthenticate(String password, String? mfaCode) async {
    final original = identity;
    final epoch = generation;
    if (!locked || verifying || original == null || password.isEmpty || !checkTab(_token)) return false;
    verifying = true;
    error = null;
    notifyListeners();
    raw.Client? c;
    try {
      c = _transport();
      final request = raw.Request('POST', _loginUri())
        ..followRedirects = false
        ..headers['Content-Type'] = 'application/json'
        ..headers['Authorization'] = 'Bearer ${_token!}'
        ..body = jsonEncode({'email':original.email,'password':password,
          if (mfaCode != null && mfaCode.isNotEmpty) 'mfa_code':mfaCode});
      final response = await c.send(request).then(raw.Response.fromStream)
          .timeout(const Duration(seconds: 25));
      if (generation != epoch) return false;
      if (response.statusCode != 200) {
        try {
          final data = jsonDecode(response.body);
          if (data is Map && (data['code'] == 'MFA_REQUIRED' || data['code'] == 'MFA_INVALID')) {
            mfaRequired = true;
            error = data['code'] == 'MFA_INVALID' ? 'Código no válido o ya utilizado. Usa un código nuevo.' : 'Ingresa el código de tu aplicación de autenticación o de recuperación.';
            return false;
          }
        } catch (_) {}
        if (response.statusCode == 401) {
          try {
            final body = jsonDecode(response.body);
            if (body is Map && body['code'] == 'AUTH_WEB_SESSION_CHANGED') {
              holdBrowserSession();
              return false;
            }
            if (body is Map && body['code'] == 'AUTH_SESSION_REVOKED') {
              invalidate();
              return false;
            }
          } catch (_) {}
        }
        if (response.statusCode == 429) {
          error = 'Demasiados intentos. Intenta más tarde.';
          return false;
        }
        error = response.statusCode == 401 || response.statusCode == 423
            ? 'No se pudo validar tu identidad. Revisa la contraseña o el acceso de la cuenta.'
            : 'No fue posible validar la sesión. Intenta nuevamente.';
        return false;
      }
      final data = jsonDecode(response.body) as Map;
      final newToken = data['token'];
      final user = data['user'];
      final next = newToken is String && user is Map ? SessionIdentity.parse(newToken, user) : null;
      final oldMarker = sessionTabMarker(_token);
      final nextMarker = newToken is String ? sessionTabMarker(newToken) : null;
      if (next == null || !original.sameAccount(next) || data['must_change_password'] == true ||
          (oldMarker != null && oldMarker != closedSessionMarker &&
           (nextMarker == null || nextMarker.split(':').first != oldMarker.split(':').first))) {
        // Never continue an operation with changed identity, role or revoked version.
        invalidate();
        return false;
      }
      if (!next.expiresAt.isAfter(_now().toUtc())) {
        error = 'El servidor devolvió una sesión vencida. Intenta nuevamente.';
        return false;
      }
      // Do not change navigation, role or the mounted form.
      try {
        await _persistToken(newToken).timeout(const Duration(seconds: 5));
      } on TimeoutException {
        if (generation == epoch) error = 'No fue posible conservar la sesión renovada. Intenta nuevamente. Los cambios pendientes siguen en el formulario.';
        return false;
      }
      if (generation != epoch || !checkTab(_token)) return false;
      try { publishTabToken(newToken); } catch (_) { holdBrowserSession(); return false; }
      _token = newToken;
      identity = next;
      _knownTokens.add(newToken);
      // Keep tokens only for this in-memory session so requests built just before
      // renewal can safely use the replacement. No cross-account replay.
      final gate = _gate;
      _gate = null;
      locked = false;
      warning = false;
      _warningDismissed = false;
      gate?.complete(true);
      tick();
      return true;
    } catch (_) {
      if (generation == epoch) error = 'No fue posible comunicarse con el servidor. El formulario sigue abierto.';
      return false;
    } finally {
      c?.close();
      if (generation == epoch) { verifying = false; notifyListeners(); }
    }
  }

  /// Revocation bypasses the session gate: an expired credential can only
  /// close its own server-side session. Never store the token for later retry.
  Future<bool> revokeOnServer(String token) async {
    raw.Client? c;
    try {
      c = _transport();
      final request = raw.Request('POST', _loginUri().resolve('logout'))
        ..followRedirects = false
        ..headers['Authorization'] = 'Bearer $token';
      final response = await c.send(request).then(raw.Response.fromStream)
          .timeout(const Duration(seconds: 8));
      if (response.statusCode == 204) return true;
      if (response.statusCode == 401) {
        final data = jsonDecode(response.body);
        if (data is Map && data['code'] == 'AUTH_WEB_SESSION_CHANGED') { holdBrowserSession(); return false; }
        return data is Map && data['code'] == 'AUTH_TOKEN_INVALID';
      }
      return false;
    } catch (_) { return false; }
    finally { c?.close(); }
  }

  void invalidate() {
    // Invalid/revoked/disabled is deliberately NOT the recoverable expiration case.
    if (browserSessionChanged || (_token != null && !checkTab(_token))) return;
    end();
    if (_authTransition) { _logoutAfterTransition = true; } else { onLogout?.call(); }
  }
}

/// Keep the Navigator and its subtree mounted; cover it rather than replacing
/// routes. The password field is never part of a form draft.
class SessionShield extends StatelessWidget {
  final Widget child;
  final SessionManager? session;
  const SessionShield({super.key, required this.child, this.session});
  @override
  Widget build(BuildContext context) {
    final current = session ?? fvSession;
    return ListenableBuilder(
    listenable: current,
    child: child,
    builder: (context, content) {
      final locked = current.locked;
      return Stack(fit: StackFit.expand, children: [
        ExcludeFocus(excluding: locked, child: ExcludeSemantics(excluding: locked,
          child: IgnorePointer(ignoring: locked, child: content!))),
        if (current.warning && !locked)
          Align(alignment: Alignment.topCenter, child: SafeArea(child: Material(
            color: Theme.of(context).colorScheme.surface,
            elevation: 5, borderRadius: BorderRadius.circular(12),
            child: Padding(padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              child: Wrap(crossAxisAlignment: WrapCrossAlignment.center, children: [
                const Text('Tu sesión está próxima a vencer.'),
                TextButton(onPressed: current.lock, child: const Text('Renovar ahora')),
                Semantics(label: 'Ocultar aviso', button: true, child: IconButton(onPressed: current.dismissWarning, icon: const Icon(Icons.close))),
              ])),
          ))),
        if (locked) Positioned.fill(
          // The MaterialApp builder is ABOVE its Navigator. The password
          // field needs its own Overlay, without replacing the live Navigator.
          child: Overlay.wrap(child: _SessionLock(session: current)),
        ),
      ]);
    },
    );
  }
}

class _SessionLock extends StatefulWidget {
  final SessionManager session;
  const _SessionLock({required this.session});
  @override
  State<_SessionLock> createState() => _SessionLockState();
}

class _SessionLockState extends State<_SessionLock> {
  SessionManager get session => widget.session;
  final password = TextEditingController();
  final factor = TextEditingController();
  bool obscure = true;
  bool confirmExit = false;
  @override
  void dispose() { password.dispose(); factor.dispose(); super.dispose(); }
  Future<void> submit() async {
    if (password.text.isEmpty || session.verifying) return;
    final value = password.text;
    final code = factor.text.trim();
    if (session.mfaRequired && code.isEmpty) return;
    password.clear();
    factor.clear();
    await session.reauthenticate(value, mfaCode: code.isEmpty ? null : code);
  }
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (session.browserSessionChanged) {
      return Material(color: theme.colorScheme.surface,
        child: SafeArea(child: Center(child: Padding(padding: const EdgeInsets.all(24),
          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(Icons.lock_outline, size: 44, color: theme.colorScheme.primary),
              const SizedBox(height: 16),
              Text('La sesión de esta pestaña cambió', style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
              const SizedBox(height: 12),
              const Text('El formulario sigue abierto, pero no se enviarán operaciones con otra sesión. No se adoptarán automáticamente sus credenciales.', textAlign: TextAlign.center),
              const SizedBox(height: 12),
              if (!confirmExit) TextButton(onPressed: () => setState(() => confirmExit = true), child: const Text('Salir de esta vista')),
              if (confirmExit) ...[
                const Text('Al salir, se cerrará el formulario. Los borradores locales ya protegidos se conservan. Puedes recargar la página para recuperar la sesión vigente o volver a ingresar.'),
                TextButton(onPressed: () => setState(() => confirmExit = false), child: const Text('Volver')),
                OutlinedButton(onPressed: session.leaveStaleTab, child: const Text('Confirmar salida de esta vista')),
              ],
            ]))))));
    }
    return Material(color: theme.colorScheme.surface,
      child: SafeArea(child: Center(child: SingleChildScrollView(padding: const EdgeInsets.all(24),
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 460),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Icon(Icons.lock_outline, size: 44, color: theme.colorScheme.primary),
            const SizedBox(height: 18),
            Text(session.expiredAt(session._now().toUtc()) ? 'Tu sesión ha expirado' : 'Renovar sesión',
              style: theme.textTheme.headlineSmall, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            const Text('El formulario permanece abierto. Valida tu identidad para continuar. Si había una solicitud rechazada por vencimiento, se reintentará una sola vez.', textAlign: TextAlign.center),
            const SizedBox(height: 18),
            Text(session.identity?.email ?? '', textAlign: TextAlign.center),
            const SizedBox(height: 12),
            TextField(controller: password, obscureText: obscure, autofocus: true,
              enabled: !session.verifying, autocorrect: false, enableSuggestions: false, enableInteractiveSelection: false,
              onSubmitted: (_) => submit(), decoration: InputDecoration(labelText: 'Contraseña',
                border: const OutlineInputBorder(), suffixIcon: IconButton(onPressed: () => setState(() => obscure = !obscure),
                  icon: Icon(obscure ? Icons.visibility_off : Icons.visibility)))),
            if (session.mfaRequired) Padding(padding: const EdgeInsets.only(top: 12),
              child: TextField(controller: factor, obscureText: true, enabled: !session.verifying,
                autocorrect: false, enableSuggestions: false, maxLength: 35,
                onSubmitted: (_) => submit(), decoration: const InputDecoration(
                  labelText: 'Código de verificación o recuperación', border: OutlineInputBorder()))),
            if (session.error != null) Padding(padding: const EdgeInsets.only(top: 12),
              child: Text(session.error!, style: TextStyle(color: theme.colorScheme.error))),
            const SizedBox(height: 16),
            FilledButton(onPressed: session.verifying ? null : submit,
              child: Text(session.verifying ? 'Validando...' : 'Validar y continuar')),
            if (!confirmExit)
              TextButton(onPressed: session.verifying ? null : () => setState(() => confirmExit = true), child: const Text('Cerrar sesión')),
            if (confirmExit) ...[
              const Text('Se cerrará el formulario y se cancelarán las operaciones pendientes. Solo podrás recuperar los borradores locales protegidos previamente.'),
              TextButton(onPressed: () => setState(() => confirmExit = false), child: const Text('Volver')),
              OutlinedButton(onPressed: session.verifying ? null : session.invalidate, child: const Text('Confirmar cierre de sesión')),
            ],
          ]),
        )))),
    );
  }
}
