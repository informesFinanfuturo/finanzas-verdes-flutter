import 'package:finanzas_verdes/views/asesor/client/mipyme/botonDocumentoComoNit.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late TextEditingController nit;
  setUp(() => nit = TextEditingController());
  tearDown(() => nit.dispose());

  Future<void> render(WidgetTester tester, Object? documento,
      {String tipo = 'Natural', bool habilitado = true}) async {
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(body: Column(children: [
        TextField(controller: nit),
        BotonDocumentoComoNit(
          documento: documento,
          tipoPersona: tipo,
          nitController: nit,
          habilitado: habilitado,
        ),
      ])),
    ));
  }

  Finder boton() => find.byKey(const ValueKey('usarDocumentoComoNit'));

  testWidgets('Copia documento del cliente solo al pulsar', (tester) async {
    await render(tester, '9990002551');
    expect(nit.text, isEmpty);
    await tester.tap(boton());
    expect(nit.text, '9990002551');
    expect(nit.selection.baseOffset, 10);
  });

  testWidgets('Conserva el NIT existente y permite editarlo manualmente', (tester) async {
    nit.text = '9990002651';
    await render(tester, '9990002551');
    expect(nit.text, '9990002651');
    await tester.tap(boton());
    expect(nit.text, '9990002551');
    await tester.enterText(find.byType(TextField), '9990002651');
    expect(nit.text, '9990002651');
  });

  testWidgets('Acepta seis digitos y conserva ceros iniciales', (tester) async {
    await render(tester, ' 012345 ');
    await tester.tap(boton());
    expect(nit.text, '012345');
  });

  testWidgets('Once digitos no se copian ni se truncan', (tester) async {
    await render(tester, '99900002551');
    expect(tester.widget<TextButton>(boton()).onPressed, isNull);
    expect(find.textContaining('6 y 10'), findsOneWidget);
    expect(nit.text, isEmpty);
  });

  testWidgets('Documento faltante y documento no numerico', (tester) async {
    await render(tester, null);
    expect(tester.widget<TextButton>(boton()).onPressed, isNull);
    expect(find.textContaining('no tiene documento'), findsOneWidget);
    await render(tester, 'ABC123456');
    expect(tester.widget<TextButton>(boton()).onPressed, isNull);
    expect(nit.text, isEmpty);
  });

  testWidgets('No ofrece copia en persona juridica', (tester) async {
    nit.text = '900123456';
    await render(tester, '9990002551', tipo: 'Jurídica');
    expect(boton(), findsNothing);
    expect(nit.text, '900123456');
  });

  testWidgets('No permite copiar mientras se guarda', (tester) async {
    await render(tester, '9990002551', habilitado: false);
    expect(tester.widget<TextButton>(boton()).onPressed, isNull);
  });
}
