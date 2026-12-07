import 'dart:convert';
import 'dart:typed_data';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:get_storage/get_storage.dart';
import 'package:finanzas_verdes/services/session_http.dart' as http;

class FveNegociacionException implements Exception {
  final String mensaje;
  FveNegociacionException(this.mensaje);
  @override String toString() => mensaje;
}

class FveNegociacionApi {
  static Future<Map<String, dynamic>> solicitud(
      int idProceso, String metodo, String ruta,
      [Map<String, dynamic>? datos]) async {
    final token = GetStorage().read('token');
    final uri = Uri.parse('${Global.baseUrl}fve/procesos/$idProceso/negociacion$ruta');
    final headers = {'Authorization':'Bearer $token', 'Content-Type':'application/json'};
    late http.Response r;
    try {
      if(metodo == 'POST') {
        r = await http.post(uri,headers:headers,body:jsonEncode(datos ?? {}), timeout: const Duration(seconds: 45));
      } else {
        r = await http.get(uri,headers:headers, timeout: const Duration(seconds: 45));
      }
    } catch(e) {
      throw FveNegociacionException('No hay conexion con FVE. Verifica internet e intentalo de nuevo.');
    }
    dynamic parsed;
    try { parsed=jsonDecode(r.body); } catch(_) { parsed={}; }
    final resp=parsed is Map ? Map<String,dynamic>.from(parsed):<String,dynamic>{};
    if(r.statusCode == 401) throw FveNegociacionException('Sesion caducada. Inicia sesion de nuevo.');
    if(r.statusCode < 200 || r.statusCode >= 300) {
      throw FveNegociacionException('${resp['error'] ?? 'Error HTTP ${r.statusCode}'}');
    }
    return resp;
  }
  static Future<Uint8List> vistaPreviaPdf(int idProceso, int idPropuesta) =>
      _obtenerPdf(idProceso, idPropuesta, vistaPrevia: true);

  static Future<Uint8List> pdf(int idProceso, int idPropuesta) =>
      _obtenerPdf(idProceso, idPropuesta, vistaPrevia: false);

  static Future<Uint8List> _obtenerPdf(int idProceso, int idPropuesta,
      {required bool vistaPrevia}) async {
    final token=GetStorage().read('token');
    if (token == null || token.toString().isEmpty) {
      throw FveNegociacionException('Inicia sesion para consultar el PDF.');
    }
    final extra = vistaPrevia ? '/vista-previa' : '/pdf';
    late http.Response r;
    try {
      r=await http.get(Uri.parse('${Global.baseUrl}fve/procesos/$idProceso/negociacion/propuestas/$idPropuesta$extra'),
        headers:{'Authorization':'Bearer $token'}, timeout: const Duration(seconds: 90));
    }catch(_){throw FveNegociacionException('No se pudo obtener el PDF. Comprueba la conexion.');}
    if(r.statusCode != 200) {
      String mensaje = 'No se pudo obtener el PDF (HTTP ${r.statusCode}).';
      try {
        final json = jsonDecode(utf8.decode(r.bodyBytes));
        if (json is Map && json['error'] != null) mensaje = json['error'].toString();
      } catch (_) {}
      throw FveNegociacionException(mensaje);
    }
    if(r.bodyBytes.length < 8 || !utf8.decode(r.bodyBytes.take(4).toList(),allowMalformed:true).startsWith('%PDF')) {
      throw FveNegociacionException('El servidor no devolvio un documento PDF valido.');
    }
    return r.bodyBytes;
  }
}
