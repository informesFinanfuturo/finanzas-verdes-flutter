import 'package:finanzas_verdes/views/asesor/client/activo/campoTecnicoVerde.dart';
import 'package:finanzas_verdes/views/asesor/client/activo/capacidadBatidorasMolinos.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const l = CapacidadBatidorasMolinos.litros;
  const kg = CapacidadBatidorasMolinos.kilogramos;
  const unknown = CapacidadBatidorasMolinos.desconocido;

  test('unidad inicial conserva los valores existentes', () {
    expect(CapacidadBatidorasMolinos.unidadInicial('5', ''), l);
    expect(CapacidadBatidorasMolinos.unidadInicial('', '2.5'), kg);
    expect(CapacidadBatidorasMolinos.unidadInicial('5', '2.5'), l);
    expect(CapacidadBatidorasMolinos.unidadInicial('', ''), isNull);
  });

  test('sugerencias no mezclan ni seleccionan unidades ambiguas', () {
    expect(CapacidadBatidorasMolinos.admiteSugerencia(l, null, {l: 5}), isTrue);
    expect(CapacidadBatidorasMolinos.admiteSugerencia(l, null, {l: 5, kg: 5}), isFalse);
    expect(CapacidadBatidorasMolinos.admiteSugerencia(kg, l, {kg: 5}), isFalse);
    expect(CapacidadBatidorasMolinos.admiteSugerencia(l, unknown, {l: 5}), isFalse);
  });

  test('conserva capacidades historicas si no se editan y guarda solo la unidad elegida', () {
    expect(CapacidadBatidorasMolinos.incluirAlGuardar(l, l, false), isTrue);
    expect(CapacidadBatidorasMolinos.incluirAlGuardar(kg, l, false), isTrue);
    expect(CapacidadBatidorasMolinos.incluirAlGuardar(l, kg, true), isFalse);
    expect(CapacidadBatidorasMolinos.incluirAlGuardar(kg, kg, true), isTrue);
    expect(CapacidadBatidorasMolinos.incluirAlGuardar(l, unknown, true), isFalse);
    expect(CapacidadBatidorasMolinos.incluirAlGuardar(kg, unknown, true), isFalse);
    expect(CapacidadBatidorasMolinos.incluirAlGuardar('potencia_anterior_w', kg, true), isTrue);
  });

  testWidgets('una capacidad visible, cambio de unidad sin conversion', (tester) async {
    final litros = TextEditingController(text: '5');
    final kilos = TextEditingController();
    addTearDown(litros.dispose);
    addTearDown(kilos.dispose);
    String? unidad = l;
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: StatefulBuilder(
      builder: (context, setState) => SizedBox(width: 360,
        child: CapacidadBatidorasMolinos(unidad: unidad, controlLitros: litros,
          controlKg: kilos, onUnidadChanged: (v) => setState(() => unidad = v),
          onCapacidadChanged: (_) {})),
    ))));
    expect(find.byType(TextFormField), findsOneWidget);
    expect(find.byKey(const ValueKey('batidoras-capacidad-capacidad_actual_l')), findsOneWidget);
    final selector = find.byKey(const ValueKey('batidoras-unidad-capacidad'));
    tester.widget<DropdownButton<String>>(selector).onChanged!(kg);
    await tester.pump();
    expect(find.byType(TextFormField), findsOneWidget);
    expect(kilos.text, isEmpty);
    expect(litros.text, '5');
    await tester.enterText(find.byType(TextFormField), '3,5');
    expect(kilos.text, '3,5');
    tester.widget<DropdownButton<String>>(selector).onChanged!(unknown);
    await tester.pump();
    expect(tester.widget<TextFormField>(find.byType(TextFormField)).enabled, isFalse);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  testWidgets('lavavajillas distingue agua y electricidad aun sin valores', (tester) async {
    final agua = TextEditingController();
    final energia = TextEditingController();
    addTearDown(agua.dispose);
    addTearDown(energia.dispose);
    await tester.pumpWidget(MaterialApp(home: Scaffold(body: Column(children: [
      CampoTecnicoVerde(campo: const {'codigo': 'consumo_actual_l_ciclo',
        'etiqueta': 'Consumo actual (L/ciclo)', 'tipo': 'numero'}, controller: agua),
      CampoTecnicoVerde(campo: const {'codigo': 'consumo_actual_kwh_ciclo',
        'etiqueta': 'Consumo actual (kWh/ciclo)', 'tipo': 'numero'}, controller: energia),
    ]))));
    expect(find.text('Agua por ciclo (L)'), findsOneWidget);
    expect(find.text('Energía por ciclo (kWh)'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), '12');
    await tester.enterText(find.byType(TextFormField).at(1), '1,5');
    expect(agua.text, '12');
    expect(energia.text, '1,5');
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });
}
