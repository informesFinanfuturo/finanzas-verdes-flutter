import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/services/session_manager.dart';
import 'package:get_storage/get_storage.dart';
import 'package:http/http.dart' as raw;
export 'package:http/http.dart' hide get, post, put, patch, delete, head, read, readBytes;

const _defaultTimeout = Duration(minutes: 5);
const _maxReplayBytes = 64 * 1024 * 1024;

String? _bearer(Map<String,String> headers) {
  for (final e in headers.entries) {
    if (e.key.toLowerCase() == 'authorization') {
      return RegExp(r'^Bearer\s+(\S+)$', caseSensitive:false).firstMatch(e.value)?.group(1);
    }
  }
  return null;
}

bool _apiUri(Uri uri) => isSessionApiUri(uri, Uri.parse(Global.baseUrl));

bool isSessionApiUri(Uri uri, Uri base) {
  return ['http', 'https'].contains(uri.scheme) && uri.scheme == base.scheme &&
      uri.host == base.host && uri.port == base.port && uri.userInfo.isEmpty &&
      !uri.hasFragment && (uri.path.startsWith(base.path) ||
      uri.path.startsWith('/uploads/'));
}

/// Only an explicit code from the API's authentication middleware permits retry.
/// Network errors, 403, unknown 401, timeout and errors after controller entry never do.
String? authRejection(raw.Response r) {
  if (r.statusCode != 401) return null;
  try {
    final data = jsonDecode(r.body);
    return data is Map ? data['code']?.toString() : null;
  } catch (_) { return null; }
}

class SessionHttpClient extends raw.BaseClient {
  final SessionManager session;
  final raw.Client Function() transport;
  final Duration timeout;
  final bool Function(Uri) isApi;
  final Set<raw.Client> _inFlight = {};
  bool _closed = false;
  SessionHttpClient({SessionManager? session, raw.Client Function()? transport,
    this.timeout = _defaultTimeout, bool Function(Uri)? isApi})
    : session = session ?? fvSession, transport = transport ?? raw.Client.new,
      isApi = isApi ?? _apiUri;

  void _checkOpen() {
    if (_closed) throw const SessionFailure('Operación cancelada.');
  }

  Future<raw.Response> _attempt(raw.BaseRequest request) async {
    _checkOpen();
    final client = transport();
    _inFlight.add(client);
    try {
      // The deadline covers transport only, never the time spent typing a password.
      return await client.send(request).then(raw.Response.fromStream).timeout(timeout);
    } on TimeoutException {
      throw const SessionFailure('El servidor tardó demasiado. Verifica si la operación se guardó antes de repetirla.');
    } finally {
      _inFlight.remove(client);
      client.close();
    }
  }

  raw.StreamedResponse _stream(raw.Response r) => raw.StreamedResponse(
    Stream<List<int>>.value(r.bodyBytes), r.statusCode,
    contentLength:r.bodyBytes.length, request:r.request, headers:r.headers,
    isRedirect:r.isRedirect, persistentConnection:r.persistentConnection, reasonPhrase:r.reasonPhrase);

  @override
  Future<raw.StreamedResponse> send(raw.BaseRequest request) async {
    _checkOpen();
    final requested = _bearer(request.headers);
    final hasAuthorization = request.headers.keys.any((k) => k.toLowerCase() == 'authorization');
    if (hasAuthorization && (!isApi(request.url) || requested == null)) {
      // Reject before opening a connection. Never forward a credential outside
      // the configured API origin, including on legacy file-download paths.
      throw const SessionFailure('Destino de autorización no permitido. No se envió la operación.');
    }
    if (requested == null) {
      // Login submits a password even though it has no Authorization header.
      if (isApi(request.url)) request.followRedirects = false;
      return _stream(await _attempt(request));
    }
    if (!session.checkTab(session.token ?? requested)) throw const SessionFailure('La sesión de esta pestaña cambió. No se envió la operación.');
    request.followRedirects = false;
    final passwordChange = request.url.path.endsWith('/user/me/password');
    final factorChange = request.method == 'POST' && request.url.path.contains('/login/mfa/');
    final authMutation = passwordChange || factorChange;
    if (passwordChange && !session.active && GetStorage().read('must_change_password') == true) {
      final response = await _attempt(request);
      if (authRejection(response) == 'AUTH_WEB_SESSION_CHANGED') { session.holdBrowserSession(); throw const SessionFailure('La sesión de esta pestaña cambió.'); }
      if (!session.checkTab(requested)) throw const SessionFailure('La sesión cambió durante la operación. Comprueba su resultado.');
      return _stream(response);
    }
    if (!session.active || !session.ownsToken(requested)) {
      throw const SessionFailure('La sesión no está disponible. No se envió la operación.');
    }
    final epoch = session.generation;
    // Snapshot the actual submitted body once. Multipart boundary and bytes
    // must be exactly the same for a safe retry before controller entry.
    final canReplay = (request is raw.Request || request is raw.MultipartRequest) &&
        (request.contentLength ?? _maxReplayBytes + 1) <= _maxReplayBytes && !authMutation;
    Uint8List? bytes;
    if (canReplay) bytes = await request.finalize().toBytes().timeout(timeout);
    final headers = Map<String,String>.from(request.headers);
    headers.removeWhere((k,v) => k.toLowerCase() == 'authorization' || k.toLowerCase() == 'content-length');
    raw.BaseRequest make(String token) {
      _checkOpen();
      if (session.generation != epoch || !session.checkTab(session.token ?? token)) throw const SessionFailure('La sesión cambió. No se envió la operación.');
      if (bytes != null) {
        return raw.Request(request.method, request.url)
          ..followRedirects = false
          ..persistentConnection = request.persistentConnection
          ..maxRedirects = request.maxRedirects
          ..headers.addAll(headers)
          ..headers['Authorization'] = 'Bearer $token'
          ..bodyBytes = bytes!;
      }
      request.headers.removeWhere((k,v) => k.toLowerCase() == 'authorization');
      request.headers['Authorization'] = 'Bearer $token';
      request.followRedirects = false;
      return request;
    }
    final firstToken = authMutation ? session.authorizeWithoutRenewal(requested) : await session.authorize(requested);
    var r = await _attempt(make(firstToken));
    if (session.generation != epoch || !session.checkTab(session.token ?? requested)) throw const SessionFailure('La sesión cambió durante la operación. Comprueba su resultado.');
    if (const {'AUTH_TOKEN_EXPIRED','AUTH_TOKEN_REPLACED'}.contains(authRejection(r))) {
      if (authMutation) { session.lock(); throw const SessionFailure('Valida tu sesión y vuelve a confirmar la operación.'); }
      final next = await session.authorize(firstToken, serverRejected:true);
      _checkOpen();
      if (bytes == null) throw const SessionFailure('Sesión renovada. La operación no se ejecutó. Pulsa Guardar nuevamente.');
      r = await _attempt(make(next));
    }
    if (session.generation != epoch || !session.checkTab(session.token ?? requested)) throw const SessionFailure('La sesión cambió durante la operación. Comprueba su resultado.');
    final code = authRejection(r);
    if (code == 'AUTH_WEB_SESSION_CHANGED') {
      session.holdBrowserSession();
      throw const SessionFailure('La sesión web cambió. No se reenviará la operación.');
    }
    if (const {'AUTH_TOKEN_INVALID','AUTH_ACCOUNT_DISABLED','AUTH_SESSION_REVOKED'}.contains(code)) {
      session.invalidate();
      throw const SessionFailure('La sesión o los permisos dejaron de estar vigentes.');
    }
    if (const {'AUTH_TOKEN_EXPIRED','AUTH_TOKEN_REPLACED'}.contains(code)) {
      session.lock();
      throw const SessionFailure('La sesión volvió a vencer. Valida tu identidad y vuelve a pulsar Guardar.');
    }
    if (r.statusCode == 401 && !passwordChange) {
      // Do not let legacy 401 branches log out or treat a rejected mutation as success.
      throw const SessionFailure('El servidor rechazó la autorización. La operación no se confirmó.');
    }
    return _stream(r);
  }

  @override
  void close() {
    _closed = true;
    for (final c in _inFlight.toList()) { c.close(); }
    _inFlight.clear();
    super.close();
  }
}

Future<raw.Response> _send(String method, Uri url, {Map<String,String>? headers,
    Object? body, Encoding? encoding, Duration timeout = _defaultTimeout}) async {
  final c = SessionHttpClient(timeout:timeout);
  try {
    final r = raw.Request(method,url);
    if (headers != null) r.headers.addAll(headers);
    if (encoding != null) r.encoding = encoding;
    if (body is String) { r.body = body; }
    else if (body is List<int>) { r.bodyBytes = body; }
    else if (body is Map<String,String>) { r.bodyFields = body; }
    else if (body != null) { throw ArgumentError('Tipo de cuerpo HTTP no admitido'); }
    return await raw.Response.fromStream(await c.send(r));
  } finally { c.close(); }
}
Future<raw.Response> get(Uri url, {Map<String,String>? headers, Duration timeout = _defaultTimeout}) => _send('GET',url,headers:headers,timeout:timeout);
Future<raw.Response> head(Uri url, {Map<String,String>? headers, Duration timeout = _defaultTimeout}) => _send('HEAD',url,headers:headers,timeout:timeout);
Future<raw.Response> post(Uri url, {Map<String,String>? headers, Object? body, Encoding? encoding, Duration timeout = _defaultTimeout}) => _send('POST',url,headers:headers,body:body,encoding:encoding,timeout:timeout);
Future<raw.Response> put(Uri url, {Map<String,String>? headers, Object? body, Encoding? encoding, Duration timeout = _defaultTimeout}) => _send('PUT',url,headers:headers,body:body,encoding:encoding,timeout:timeout);
Future<raw.Response> patch(Uri url, {Map<String,String>? headers, Object? body, Encoding? encoding, Duration timeout = _defaultTimeout}) => _send('PATCH',url,headers:headers,body:body,encoding:encoding,timeout:timeout);
Future<raw.Response> delete(Uri url, {Map<String,String>? headers, Object? body, Encoding? encoding, Duration timeout = _defaultTimeout}) => _send('DELETE',url,headers:headers,body:body,encoding:encoding,timeout:timeout);
Future<raw.StreamedResponse> sendSession(raw.BaseRequest request, {Duration timeout = _defaultTimeout}) async {
  final c = SessionHttpClient(timeout:timeout);
  try { return await c.send(request); } finally { c.close(); }
}
