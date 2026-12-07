import 'package:finanzas_verdes/views/asesor/client/activo/campoTecnicoVerde.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const opciones = <String>['Incandescente', 'Halógena', 'Fluorescente compacta',
  'Tubo fluorescente T8', 'Fluorescente (tipo no identificado)', 'LED'];
const campo = <String, dynamic>{'codigo': 'tecnologia_anterior',
  'etiqueta': 'Tecnología actual', 'tipo': 'texto', 'opciones': opciones};

Future<void> montar(WidgetTester t, TextEditingController ctrl,
    List<String> cambios, Brightness brillo) async {
  t.view.physicalSize = const Size(480, 900);
  t.view.devicePixelRatio = 1;
  addTearDown(t.view.resetPhysicalSize);
  addTearDown(t.view.resetDevicePixelRatio);
  await t.pumpWidget(MaterialApp(theme: ThemeData(brightness: brillo),
    home: Scaffold(body: Padding(padding: const EdgeInsets.all(16),
      child: StatefulBuilder(builder: (context, actualizar) => Form(
        child: CampoTecnicoVerde(campo: campo, controller: ctrl,
          onChanged: (v) { cambios.add(v); actualizar(() {}); }),
      )),
    )),
  ));
  await t.pumpAndSettle();
}

Future<void> elegir(WidgetTester t, String texto) async {
  await t.tap(find.byType(DropdownButtonFormField<String>));
  await t.pumpAndSettle();
  await t.tap(find.text(texto).hitTestable().last);
  await t.pumpAndSettle();
}

void main() {
  for (final brillo in [Brightness.light, Brightness.dark]) {
    testWidgets('tecnologia luminaria seleccionable y opcional $brillo', (t) async {
      final ctrl = TextEditingController();
      addTearDown(ctrl.dispose);
      final cambios = <String>[];
      await montar(t, ctrl, cambios, brillo);
      expect(find.byType(TextFormField), findsNothing);
      expect(cambios, isEmpty);
      await elegir(t, 'Fluorescente compacta');
      expect(ctrl.text, 'Fluorescente compacta');
      await elegir(t, 'LED');
      expect(ctrl.text, 'LED');
      await elegir(t, 'No se conoce');
      expect(ctrl.text, isEmpty);
      expect(cambios, ['Fluorescente compacta', 'LED', '']);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox.shrink());
    });
  }
  testWidgets('tecnologia historica se conserva sin conversion automatica', (t) async {
    final ctrl = TextEditingController(text: 'Tubo fluorescente T12 anterior');
    addTearDown(ctrl.dispose);
    final cambios = <String>[];
    await montar(t, ctrl, cambios, Brightness.light);
    expect(ctrl.text, 'Tubo fluorescente T12 anterior');
    expect(find.text(ctrl.text).hitTestable(), findsOneWidget);
    expect(cambios, isEmpty);
    await t.pumpWidget(const SizedBox.shrink());
  });
}
