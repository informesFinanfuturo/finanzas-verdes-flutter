import 'package:flutter_test/flutter_test.dart';
import 'package:finanzas_verdes/views/asesor/client/fve/historialFve.dart';
void main(){
 test('hora Colombia independiente del dispositivo y cambio de día',(){
  expect(fechaHistorialFve('2026-11-30T15:01:41.394Z'),'30/11/2026 · 10:01');
  expect(fechaHistorialFve('2026-12-01T01:02:00Z'),'30/11/2026 · 20:02');
  expect(fechaHistorialFve('2026-11-30T10:01:00-05:00'),'30/11/2026 · 10:01');
  expect(fechaHistorialFve('2026-11-30T10:01:00'),'Fecha no disponible');
  expect(fechaHistorialFve(null),'Fecha no disponible');
 });
 test('motivo y versión del evento, sin inventar decisiones',(){
  final e=<String,dynamic>{'accion':'DECISION_CLIENTE','created_at':'2026-11-30T15:01:41.394Z','numero_version_historial':3,'decision_historial':{'decision':'suspendido','observacion':'Revisar recursos'}};
  expect(tituloHistorialFve(e),'Cliente prefiere esperar');
  expect(detalleHistorialFve(e),'Propuesta V3 · 30/11/2026 · 10:01\nMotivo: Revisar recursos');
  e['decision_historial']={'decision':'interesado','observacion':null};
  expect(tituloHistorialFve(e),'Cliente desea continuar');
  expect(detalleHistorialFve(e),'Propuesta V3 · 30/11/2026 · 10:01');
  e['decision_historial']={'decision':'desinteresado','observacion':'No desea comprar'};
  expect(tituloHistorialFve(e),'Cliente no desea continuar');
  e['accion']='NEGOCIACION_REANUDADA';e.remove('decision_historial');
  expect(tituloHistorialFve(e),'Negociación reanudada');
 });
}
