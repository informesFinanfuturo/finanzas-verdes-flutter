import 'dart:typed_data';

import 'package:finanzas_verdes/services/session_http.dart' as http;

const _tipos = <String, String>{
  'pdf': 'application/pdf',
  'doc': 'application/msword',
  'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
  'xls': 'application/vnd.ms-excel',
  'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
  'csv': 'text/csv',
};

class AdjuntoFactura {
  const AdjuntoFactura(this.bytes, this.nombre, this.extension, this.mime);
  final Uint8List bytes;
  final String nombre;
  final String extension;
  final String mime;
}

Future<AdjuntoFactura> descargarAdjuntoFactura(
  Map<String, dynamic> doc, {
  required String baseUrl,
  required String autorizacion,
  http.Client? cliente,
}) async {
  if (!RegExp(r'^Bearer\s+\S+$', caseSensitive: false).hasMatch(autorizacion) ||
      autorizacion.split(RegExp(r'\s+')).last == 'null') {
    throw StateError('La sesión no está disponible. Ingresa nuevamente.');
  }
  final base = Uri.tryParse(baseUrl.endsWith('/') ? baseUrl : '$baseUrl/');
  if (base == null || !['http', 'https'].contains(base.scheme) ||
      base.host.isEmpty || base.userInfo.isNotEmpty || base.hasQuery || base.hasFragment) {
    throw StateError('La dirección del servidor no es válida.');
  }
  // Nunca se envía la autorización a una URL tomada de los metadatos.
  final ubicacion = (doc['ubicacion'] ?? '').toString();
  final fisico = (doc['nombre_fisico'] ?? '').toString();
  final nombreFisico = fisico.isNotEmpty
      ? fisico : ubicacion.replaceAll('\\', '/').split('/').last;
  final m = RegExp(r'^[A-Za-z0-9_-]+\.(pdf|doc|docx|xls|xlsx|csv)$',
      caseSensitive: false).firstMatch(nombreFisico);
  if (m == null || m.end != nombreFisico.length) throw StateError('Tipo o nombre de documento no admitido.');
  final extension = m.group(1)!.toLowerCase();
  final mime = _tipos[extension]!;
  var nombre = (doc['nombre_original'] ?? '').toString()
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1f]'), '_').trim()
      .replaceAll(RegExp(r'[. ]+$'), '');
  if (nombre.isEmpty) nombre = nombreFisico;
  if (!nombre.toLowerCase().endsWith('.$extension')) nombre = nombreFisico;
  final uri = base.resolve('uploads/${Uri.encodeComponent(nombreFisico)}');
  final c = cliente ?? http.SessionHttpClient(timeout: const Duration(minutes: 2));
  try {
    final req = http.Request('GET', uri)
      ..followRedirects = false
      ..headers['Authorization'] = autorizacion;
    final r = await c.send(req).then(http.Response.fromStream);
    if (r.statusCode == 401) {
      throw StateError('Tu sesión expiró. Ingresa nuevamente.');
    }
    if (r.statusCode == 403) {
      throw StateError('No tienes acceso a este documento.');
    }
    if (r.statusCode == 404) {
      throw StateError('El archivo no está disponible en el servidor.');
    }
    if (r.statusCode != 200) {
      throw StateError('No fue posible obtener el documento.');
    }
    final tipo = (r.headers['content-type'] ?? '').split(';').first.trim().toLowerCase();
    if (tipo != mime || r.bodyBytes.isEmpty) {
      throw StateError('El servidor no devolvió un documento válido.');
    }
    if (extension == 'pdf') {
      final b = r.bodyBytes;
      if (b.length < 5 || String.fromCharCodes(b.take(5)) != '%PDF-') {
        throw StateError('El archivo recibido no es un PDF válido.');
      }
    }
    return AdjuntoFactura(r.bodyBytes, nombre, extension, mime);
  } finally {
    if (cliente == null) c.close();
  }
}
