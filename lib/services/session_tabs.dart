import 'dart:convert';

/// Coordination is not authentication. This is a non-authorizing marker;
/// the API still verifies the token, cookie, revocation and permissions.
const closedSessionMarker = 'closed';

String? sessionTabMarker(String? token) {
  if (token == null) return closedSessionMarker;
  try {
    final parts = token.split('.');
    if (parts.length != 3) return null;
    final claims = jsonDecode(utf8.decode(base64Url.decode(base64Url.normalize(parts[1])))) as Map;
    final sid = claims['sid'], jti = claims['jti'];
    final hex = RegExp(r'^[a-f0-9]{64}$');
    if (sid is! String || jti is! String || sid.length != 64 || jti.length != 64 || !hex.hasMatch(sid) || !hex.hasMatch(jti)) return null;
    return '$sid:$jti';
  } catch (_) { return null; }
}

bool sessionMarkerMatches(String? published, String? token) =>
    published == null || published == sessionTabMarker(token);

class SessionTabsBusy implements Exception {
  const SessionTabsBusy();
  @override
  String toString() => 'Otra pestaña está actualizando la sesión. Intenta nuevamente.';
}

abstract class SessionTabs {
  bool get enabled;
  String? readMarker();
  void writeMarker(String marker);
  Future<T> exclusive<T>(Future<T> Function() operation);
}

class LocalSessionTabs implements SessionTabs {
  const LocalSessionTabs();
  @override
  bool get enabled => false;
  @override
  String? readMarker() => null;
  @override
  void writeMarker(String marker) {}
  @override
  Future<T> exclusive<T>(Future<T> Function() operation) => operation();
}
