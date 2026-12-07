import 'package:finanzas_verdes/views/asesor/client/activo/perfilUsoActivo.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

const _parcial = 'Funciona algunas horas después del cierre';
const _apagado = 'Se apaga o desconecta completamente al cerrar';
const _selector = ValueKey('uso-real-modo');

void _textoVisible(WidgetTester t, String texto) {
  final campo = find.byKey(_selector);
  final etiqueta = find.descendant(of: campo,
    matching: find.byKey(const ValueKey('uso-real-modo-valor')));
  expect(etiqueta, findsOneWidget);
  expect(t.widget<Text>(etiqueta).data, texto);
  final parrafo = t.renderObject<RenderParagraph>(etiqueta);
  expect(parrafo.didExceedMaxLines, isFalse);
  final cajas = parrafo.getBoxesForSelection(TextSelection(
    baseOffset: 0, extentOffset: texto.length,
  ));
  expect(cajas, isNotEmpty);
  for (final caja in cajas) {
    expect(caja.top, greaterThanOrEqualTo(-1));
    expect(caja.bottom, lessThanOrEqualTo(parrafo.size.height + 1));
    expect(caja.right, lessThanOrEqualTo(parrafo.size.width + 1));
  }
  final r = t.getRect(etiqueta);
  final c = t.getRect(campo);
  expect(r.top, greaterThanOrEqualTo(c.top - 1));
  expect(r.bottom, lessThanOrEqualTo(c.bottom + 1));
  expect(t.takeException(), isNull);
}

void main() {
  for (final ancho in [360.0, 1100.0]) {
    for (final brillo in [Brightness.light, Brightness.dark]) {
      testWidgets('selector visible $ancho $brillo y conserva los datos', (t) async {
        t.view.physicalSize = Size(ancho, 900);
        t.view.devicePixelRatio = 1;
        addTearDown(t.view.resetPhysicalSize);
        addTearDown(t.view.resetDevicePixelRatio);
        final cambios = <Map<String, dynamic>>[];
        final inicial = <String, dynamic>{
          'version': 1, 'tipo_activo': 'Neveras y refrigeración',
          'modo': 'parcial', 'mediciones': {'horas_fuera_horario_dia': 2},
          'fuente': 'declarado_empresa',
        };
        await t.pumpWidget(MaterialApp(
          theme: ThemeData(brightness: brillo),
          home: Scaffold(body: SingleChildScrollView(child: Padding(
            padding: const EdgeInsets.all(16),
            child: UsoRealActivo(tipo: 'Neveras y refrigeración',
              categoria: 'NEVERAS_REFRIGERACION', inicial: inicial,
              onChanged: cambios.add),
          ))),
        ));
        await t.pumpAndSettle();
        expect(cambios, isEmpty);
        _textoVisible(t, _parcial);
        expect(find.byKey(const ValueKey('uso-real-parcial-horas_fuera_horario_dia')), findsOneWidget);
        await t.tap(find.byKey(_selector));
        await t.pumpAndSettle();
        await t.tap(find.byKey(const ValueKey('uso-real-opcion-apagado')));
        await t.pumpAndSettle();
        _textoVisible(t, _apagado);
        expect(cambios, hasLength(1));
        expect(cambios.single['modo'], 'apagado');
        expect(cambios.single['mediciones'], isEmpty);
        expect(find.byKey(const ValueKey('uso-real-parcial-horas_fuera_horario_dia')), findsNothing);
      });
    }
  }
}
