import 'package:finanzas_verdes/views/asesor/client/consumo/adjuntoFactura.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

const base = 'http://localhost:4000/api/';
const auth = 'Bearer sesion-ficticia';
const doc = {'nombre_fisico': '1796068638727.pdf', 'nombre_original': 'aguos_9899.pdf'};

Future<AdjuntoFactura> obtener(http.Client cliente, {
  Map<String, dynamic> datos = doc,
  String url = base,
  String token = auth,
}) => descargarAdjuntoFactura(datos, baseUrl: url, autorizacion: token, cliente: cliente);

void main() {
  test('PDF: consulta autenticada, nombre original y bytes', () async {
    final c = MockClient((r) async {
      expect(r.url.toString(), '${base}uploads/1796068638727.pdf');
      expect(r.headers['Authorization'], auth);
      expect(r.followRedirects, isFalse);
      return http.Response('%PDF-1.4\n', 200, headers: {'content-type': 'application/pdf'});
    });
    final adjunto = await obtener(c);
    expect(adjunto.nombre, 'aguos_9899.pdf');
    expect(adjunto.extension, 'pdf');
    expect(String.fromCharCodes(adjunto.bytes), '%PDF-1.4\n');
  });
  test('conserva prefijo y dominio configurados, no URL del registro', () async {
    final c = MockClient((r) async {
      expect(r.url.toString(), 'https://ejemplo.invalid/fve/api/uploads/123.pdf');
      return http.Response('%PDF-1.4\n', 200, headers: {'content-type': 'application/pdf'});
    });
    await obtener(c, url: 'https://ejemplo.invalid/fve/api', datos: {
      'ubicacion': 'https://otro.invalid/123.pdf',
      'nombre_original': 'Factura.pdf',
    });
  });
  for (final formato in {
    'doc': 'application/msword',
    'docx': 'application/vnd.openxmlformats-officedocument.wordprocessingml.document',
    'xls': 'application/vnd.ms-excel',
    'xlsx': 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    'csv': 'text/csv',
  }.entries) {
    test('recupera ${formato.key} con el MIME correspondiente', () async {
      final c = MockClient((r) async => http.Response('archivo de prueba', 200,
          headers: {'content-type': '${formato.value}; charset=utf-8'}));
      final a = await obtener(c, datos: {'nombre_fisico':'123.${formato.key}',
        'nombre_original':'Prueba.${formato.key}'});
      expect(a.mime, formato.value);
      expect(a.extension, formato.key);
    });
  }
  for (final status in [401, 403, 404, 302, 500]) {
    test('respuesta HTTP $status no se abre como documento', () async {
      final c = MockClient((r) async => http.Response('Error', status));
      await expectLater(obtener(c), throwsStateError);
    });
  }
  test('rechaza respuestas HTML, PDF invalido y contenido vacio', () async {
    for (final r in [
      http.Response('<html></html>',200,headers:{'content-type':'text/html'}),
      http.Response('No es PDF',200,headers:{'content-type':'application/pdf'}),
      http.Response('',200,headers:{'content-type':'application/pdf'}),
    ]) {
      await expectLater(obtener(MockClient((_) async => r)),throwsStateError);
    }
  });
  test('sin token valido no realiza peticiones', () async {
    final c = MockClient((_) async => throw TestFailure('No debe consultar'));
    for (final token in ['', 'Bearer null', 'Bearer ']) {
      await expectLater(obtener(c,token:token),throwsStateError);
    }
  });
  test('no admite nombres fisicos arbitrarios o recorrido de directorios', () async {
    final c = MockClient((_) async => throw TestFailure('No debe consultar'));
    for (final nombre in ['../123.pdf','123.pdf.exe','123.html','123.pdf\n','/123.pdf']) {
      await expectLater(obtener(c,datos:{'nombre_fisico':nombre}),throwsStateError);
    }
  });
  test('sanea nombre original para guardar', () async {
    final c = MockClient((_) async => http.Response('%PDF-1.4',200,
        headers:{'content-type':'application/pdf'}));
    final a = await obtener(c, datos:{'nombre_fisico':'123.pdf','nombre_original':'A/B:Factura.pdf'});
    expect(a.nombre,'A_B_Factura.pdf');
  });
}
