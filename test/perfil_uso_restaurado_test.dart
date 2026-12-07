import 'package:finanzas_verdes/views/asesor/client/activo/perfilUsoActivo.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Map<String, dynamic> real(String tipo, String modo, [Map<String, dynamic> datos = const {}]) => {
  'version': 1, 'tipo_activo': tipo, 'modo': modo,
  'mediciones': datos, 'fuente': 'declarado_empresa',
};

Future<void> render(WidgetTester t, List<Map<String, dynamic>?> cambios, {
  String tipo = 'Neveras', String categoria = 'NEVERAS_REFRIGERACION',
  Map<String, dynamic>? inicial, dynamic historial,
}) async {
  t.view.physicalSize = const Size(1200, 1000);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(home: Scaffold(body: SingleChildScrollView(child: Form(
    child: PerfilUsoActivo(tipo: tipo, nombre: tipo, categoria: categoria,
      inicial: inicial, historialUso: historial,
      horarioEmpresa: const {'version': 1, 'confirmado': true, 'dias': {
        'lunes': {'inicio': '08:00', 'fin': '18:00'},
      }}, onChanged: cambios.add),
  )))));
  await t.pumpAndSettle();
}

Future<void> elegir(WidgetTester t, String texto) async {
  final selector = find.byKey(const ValueKey('uso-real-modo'));
  await t.ensureVisible(selector);
  await t.tap(selector);
  await t.pumpAndSettle();
  await t.tap(find.text(texto).last);
  await t.pumpAndSettle();
}

void main() {
  testWidgets('nevera: apagado, continuo y parcial con horas opcionales', (t) async {
    final cambios = <Map<String, dynamic>?>[];
    await render(t, cambios);
    expect(find.text('¿Qué sucede con el refrigerador al terminar la jornada?'), findsOneWidget);
    expect(cambios, isEmpty);
    await elegir(t, 'Se apaga o desconecta completamente al cerrar');
    expect(cambios.last, real('Neveras', 'apagado'));
    await elegir(t, 'Funciona algunas horas después del cierre');
    final campo = find.byKey(const ValueKey('uso-real-parcial-horas_fuera_horario_dia'));
    expect(campo, findsOneWidget);
    expect(cambios.last, real('Neveras', 'parcial'));
    await t.enterText(campo, '2,5');
    expect(cambios.last, real('Neveras', 'parcial', {'horas_fuera_horario_dia': 2.5}));
    await elegir(t, 'Permanece conectado las 24 horas');
    expect(campo, findsNothing);
    expect(cambios.last, real('Neveras', 'continuo'));
    expect(t.takeException(), isNull);
  });
  testWidgets('carga la respuesta historica sin emitir cambios al abrir', (t) async {
    final cambios = <Map<String, dynamic>?>[];
    final previo = real('Neveras', 'parcial', {'horas_fuera_horario_dia': 3});
    await render(t, cambios, inicial: previo);
    final campo = find.byKey(const ValueKey('uso-real-parcial-horas_fuera_horario_dia'));
    expect(campo, findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(cambios, isEmpty);
  });
  testWidgets('recupera historial solo cuando el asesor lo selecciona', (t) async {
    final cambios = <Map<String, dynamic>?>[];
    final previo = real('Neveras', 'apagado');
    await render(t, cambios, historial: [{'perfil': previo}]);
    expect(cambios, isEmpty);
    await t.tap(find.text('Recuperar respuesta anterior'));
    await t.pumpAndSettle();
    expect(cambios.last, previo);
    expect(find.text('Recuperar respuesta anterior'), findsNothing);
  });
  testWidgets('uso fuera de jornada no modifica el dato V3 existente', (t) async {
    final cambios = <Map<String, dynamic>?>[];
    final previo = {...real('Televisores', 'horas', {'horas_uso_dia': 8}), 'metodologia': 'SV_V3'};
    await render(t, cambios, tipo: 'Televisores', categoria: 'TELEVISORES', inicial: previo);
    await elegir(t, 'Permanece en modo de espera');
    expect(cambios.last, {...previo, 'uso_real': real('Televisores', 'espera')});
    expect(t.takeException(), isNull);
  });
  testWidgets('captura de griferia vuelve a estar disponible', (t) async {
    final cambios = <Map<String, dynamic>?>[];
    await render(t, cambios, tipo: 'Grifos', categoria: 'GRIFERIA');
    await elegir(t, 'También se utiliza fuera de la jornada');
    final campo = find.byKey(const ValueKey('uso-real-uso_fuera-minutos_uso_dia'));
    await t.enterText(campo, '12');
    expect(cambios.last, real('Grifos', 'uso_fuera', {'minutos_uso_dia': 12}));
  });
  testWidgets('horas adicionales fuera de rango no se emiten', (t) async {
    final cambios = <Map<String, dynamic>?>[];
    await render(t, cambios);
    await elegir(t, 'Funciona algunas horas después del cierre');
    final n = cambios.length;
    await t.enterText(find.byKey(const ValueKey('uso-real-parcial-horas_fuera_horario_dia')), '25');
    await t.pumpAndSettle();
    expect(cambios.length, n);
    expect(find.text('Ingresa un valor entre 0 y 24.'), findsOneWidget);
  });
}
