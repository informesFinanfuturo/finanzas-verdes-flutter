import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:finanzas_verdes/services/mfa_qr.dart';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/main.dart';
import 'package:finanzas_verdes/services/session_http.dart' as http;
import 'package:finanzas_verdes/services/session_manager.dart';

Future<Map<String, dynamic>> _mfaRequest(String operation, [Map<String, dynamic>? data]) async {
  final token = fvSession.token;
  if (token == null) throw const SessionFailure('Inicia sesión nuevamente.');
  final uri = Uri.parse('${Global.baseUrl}login/mfa/$operation');
  final headers = {'Authorization': 'Bearer $token', 'Content-Type': 'application/json'};
  final response = data == null
      ? await http.get(uri, headers: headers, timeout: const Duration(seconds: 30))
      : await http.post(uri, headers: headers, body: jsonEncode(data), timeout: const Duration(seconds: 30));
  final parsed = jsonDecode(response.body);
  if (parsed is! Map) throw const SessionFailure('Respuesta no válida.');
  final result = Map<String, dynamic>.from(parsed);
  if (response.statusCode != 200) {
    throw SessionFailure(result['error']?.toString() ?? 'No fue posible confirmar la operación.');
  }
  return result;
}

class MfaSettingsCard extends StatefulWidget {
  const MfaSettingsCard({super.key});
  @override
  State<MfaSettingsCard> createState() => _MfaSettingsCardState();
}

class _MfaSettingsCardState extends State<MfaSettingsCard> {
  Map<String, dynamic>? status;
  bool loading = true;
  bool failed = false;
  @override
  void initState() { super.initState(); load(); }
  Future<void> load() async {
    if (mounted) setState(() { loading = true; failed = false; });
    try {
      final data = await _mfaRequest('status');
      if (mounted) setState(() => status = data);
    } catch (_) { if (mounted) setState(() => failed = true); }
    finally { if (mounted) setState(() => loading = false); }
  }
  Future<void> manage() async {
    final changed = await showDialog<bool>(context: context, barrierDismissible: false,
      builder: (_) => _MfaDialog(enabled: status?['enabled'] == true));
    if (!mounted) return;
    if (changed == true) {
      // Server revokes the previous MFA revision, including the current session.
      controller.logOut();
    } else { await load(); }
  }
  @override
  Widget build(BuildContext context) {
    final role = fvSession.identity?.roleName;
    final admin = role == 'administrador' || role == 'super administrador';
    if (!admin && status?['enabled'] != true) return const SizedBox.shrink();
    final enabled = status?['enabled'] == true;
    return Padding(padding: const EdgeInsets.only(bottom: 24), child: Card(
      child: Padding(padding: const EdgeInsets.all(20), child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(children: [Icon(Icons.security), SizedBox(width: 10), Expanded(child: Text('Verificación en dos pasos', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)))]),
          const SizedBox(height: 8),
          if (loading) const LinearProgressIndicator()
          else if (failed) ...[
            const Text('No fue posible consultar la configuración.'),
            TextButton(onPressed: load, child: const Text('Reintentar')),
          ] else if (status != null) ...[
            Text(enabled ? 'Activada · Códigos de recuperación disponibles: ${status!['recovery_remaining']}' : 'Desactivada. Activación voluntaria en DEMO.'),
            const SizedBox(height: 8),
            Text(enabled ? 'Para desactivarla, se requiere la contraseña y un código válido.' : 'Guarda tus cambios pendientes antes de configurar el segundo factor.'),
            const SizedBox(height: 12),
            if (!enabled && status!['setup_available'] != true) const Text('La configuración requiere una clave de seguridad adecuada. Contacta al responsable técnico.'),
            FilledButton(onPressed: enabled || (status!['eligible'] == true && status!['setup_available'] == true) ? manage : null,
              child: Text(enabled ? 'Desactivar verificación' : 'Configurar verificación')),
          ],
        ],
      )),
    ));
  }
}

class _MfaDialog extends StatefulWidget {
  final bool enabled;
  const _MfaDialog({required this.enabled});
  @override
  State<_MfaDialog> createState() => _MfaDialogState();
}

class _MfaDialogState extends State<_MfaDialog> {
  final password = TextEditingController();
  final code = TextEditingController();
  Map<String, dynamic>? setup;
  String? error;
  bool saved = false;
  bool busy = false;
  @override
  void dispose() { password.dispose(); code.dispose(); setup = null; super.dispose(); }
  Future<void> submit() async {
    if (busy || password.text.isEmpty) return;
    if ((widget.enabled || setup != null) && code.text.trim().isEmpty) return;
    if (setup != null && !saved) return;
    setState(() { busy = true; error = null; });
    try {
      final operation = widget.enabled ? 'disable' : setup == null ? 'start' : 'confirm';
      final data = <String, dynamic>{'password': password.text,
        if (widget.enabled || setup != null) 'mfa_code': code.text.trim(),
        if (setup != null) ...{'ticket': setup!['ticket'], 'codes_saved': saved}};
      password.clear(); code.clear();
      final result = await _mfaRequest(operation, data);
      if (!mounted) return;
      if (operation == 'start') {
        if (result['ticket'] is! String || result['uri'] is! String || result['secret'] is! String ||
            result['codes'] is! List || (result['codes'] as List).length != 10 ||
            (result['codes'] as List).any((x) => x is! String)) {
          throw const SessionFailure('No fue posible preparar la configuración.');
        }
        setState(() { setup = result; saved = false; });
      } else if (result['sign_in_again'] == true) {
        // PopScope blocks back navigation while busy, so clear the flag first.
        setState(() => busy = false);
        Navigator.of(context).pop(true);
      } else { throw const SessionFailure('No se confirmó la operación.'); }
    } catch (e) {
      if (mounted) setState(() => error = e is SessionFailure ? e.message : 'No fue posible confirmar la operación. Si la conexión se interrumpió, comprueba el estado al iniciar sesión nuevamente.');
    } finally { if (mounted) setState(() => busy = false); }
  }
  @override
  Widget build(BuildContext context) {
    final configuring = setup != null;
    return PopScope(canPop: !busy, child: AlertDialog(
      title: Text(widget.enabled ? 'Desactivar verificación' : 'Configurar verificación en dos pasos'),
      content: SizedBox(width: 440, child: SingleChildScrollView(child: Column(
        mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!widget.enabled && !configuring) const Text('Confirma tu contraseña. Necesitas Microsoft Authenticator, Google Authenticator u otra aplicación compatible con TOTP. La activación cerrará las sesiones anteriores.'),
          if (widget.enabled) const Text('Ingresa la contraseña y un código nuevo de tu aplicación o de recuperación. Se revocarán las sesiones anteriores.'),
          if (configuring) ...[
            const Text('1. Escanea este QR en tu aplicación de autenticación. Si no puedes escanearlo, introduce la clave manualmente (código por tiempo, 30 segundos).'),
            const SizedBox(height: 8),
            Center(child: SizedBox.square(dimension: 240, child: CustomPaint(painter: MfaQrPainter(setup!['uri'] as String)))),
            SelectableText(setup!['secret'] as String, textAlign: TextAlign.center),
            const SizedBox(height: 16),
            const Text('2. Guarda estos diez códigos en un lugar seguro fuera del aplicativo. Cada código funciona una sola vez. No se mostrarán nuevamente. No compartas el QR ni la clave.'),
            const SizedBox(height: 8),
            SelectableText((setup!['codes'] as List).join('\n'), style: const TextStyle(fontFamily: 'monospace')),
            CheckboxListTile(value: saved, onChanged: busy ? null : (v) => setState(() => saved = v == true),
              title: const Text('Guardé los códigos de recuperación.'), contentPadding: EdgeInsets.zero),
            const Text('3. Confirma con tu contraseña y el código de seis dígitos. La configuración vence en diez minutos.'),
          ],
          const SizedBox(height: 12),
          TextField(controller: password, obscureText: true, enabled: !busy, autocorrect: false, enableSuggestions: false,
            decoration: const InputDecoration(labelText: 'Contraseña actual', border: OutlineInputBorder())),
          if (widget.enabled || configuring) ...[
            const SizedBox(height: 12),
            TextField(controller: code, obscureText: true, enabled: !busy, autocorrect: false, enableSuggestions: false,
              maxLength: widget.enabled ? 35 : 6, onSubmitted: (_) => submit(), decoration: InputDecoration(
                labelText: widget.enabled ? 'Código de verificación o recuperación' : 'Código de seis dígitos', border: const OutlineInputBorder())),
          ],
          if (error != null) Text(error!, style: TextStyle(color: Theme.of(context).colorScheme.error)),
          if (busy) const LinearProgressIndicator(),
        ],
      ))),
      actions: [
        TextButton(onPressed: busy ? null : () => Navigator.of(context).pop(false), child: const Text('Cancelar')),
        if (configuring) TextButton(onPressed: busy ? null : () => setState(() { setup = null; saved = false; error = null; password.clear(); code.clear(); }), child: const Text('Generar de nuevo')),
        FilledButton(onPressed: busy || (configuring && !saved) ? null : submit,
          child: Text(widget.enabled ? 'Desactivar' : configuring ? 'Activar' : 'Continuar')),
      ],
    ));
  }
}

