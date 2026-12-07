import 'package:finanzas_verdes/views/asesor/client/mipyme/trayectoriaEmpresa.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final perfil = <String, dynamic>{
    'version_captura': 3,
    'revision': 1,
    'experiencia': {'modo': 'aproximado', 'anios': 17},
    'negocio': {'modo': 'aproximado', 'anios': 20},
    'ubicacion': {'modo': 'aproximado', 'anios': 22},
    'preexistente': 'si',
    'establecimiento': {'modo': 'aproximado', 'anios': 30},
  };
  Finder grupo(String campo) => find.byKey(ValueKey('trayectoria-$campo'));
  Finder valor(String campo) => find.byKey(ValueKey('valor-$campo-anios'));

  Future<void> render(WidgetTester tester, double ancho, {double escala = 1}) async {
    tester.view.physicalSize = Size(ancho, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.pumpWidget(MaterialApp(
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(textScaler: TextScaler.linear(escala)),
        child: child!,
      ),
      home: Scaffold(body: SingleChildScrollView(child: Form(
        child: TrayectoriaEmpresaEditor(inicial: perfil),
      ))),
    ));
    await tester.pumpAndSettle();
  }

  void comprobarAnchos(WidgetTester tester) {
    for (final campo in ['experiencia', 'negocio', 'ubicacion']) {
      expect(tester.getSize(valor(campo)).width, lessThanOrEqualTo(238.01));
    }
    expect(valor('establecimiento'), findsNothing);
    expect(find.byKey(const ValueKey('trayectoria-preexistente')), findsNothing);
    expect(tester.takeException(), isNull);
  }

  testWidgets('escritorio: panel compacto y tres columnas alineadas', (tester) async {
    await render(tester, 1400);
    final e = tester.getTopLeft(grupo('experiencia'));
    final n = tester.getTopLeft(grupo('negocio'));
    final u = tester.getTopLeft(grupo('ubicacion'));
    expect(e.dy, closeTo(n.dy, 0.1));
    expect(e.dy, closeTo(u.dy, 0.1));
    expect(e.dx, lessThan(n.dx));
    expect(n.dx, lessThan(u.dx));
    expect(tester.getSize(find.byKey(const ValueKey('trayectoria-panel'))).width, lessThanOrEqualTo(780.01));
    final campos = ['experiencia', 'negocio', 'ubicacion'];
    for (final campo in campos) {
      expect(tester.getTopLeft(valor(campo)).dy, closeTo(tester.getTopLeft(valor('experiencia')).dy, 0.1));
    }
    comprobarAnchos(tester);
  });

  testWidgets('tablet: dos columnas y salto a la siguiente fila', (tester) async {
    await render(tester, 640);
    final e = tester.getTopLeft(grupo('experiencia'));
    final n = tester.getTopLeft(grupo('negocio'));
    final u = tester.getTopLeft(grupo('ubicacion'));
    expect(e.dy, closeTo(n.dy, 0.1));
    expect(n.dx, greaterThan(e.dx));
    expect(u.dx, closeTo(e.dx, 0.1));
    expect(u.dy, greaterThan(e.dy));
    comprobarAnchos(tester);
  });

  testWidgets('móvil: una columna sin controles desbordados', (tester) async {
    await render(tester, 360);
    final e = tester.getTopLeft(grupo('experiencia'));
    final n = tester.getTopLeft(grupo('negocio'));
    final u = tester.getTopLeft(grupo('ubicacion'));
    expect(e.dx, closeTo(n.dx, 0.1));
    expect(e.dx, closeTo(u.dx, 0.1));
    expect(e.dy, lessThan(n.dy));
    expect(n.dy, lessThan(u.dy));
    comprobarAnchos(tester);
  });

  testWidgets('cambio de ancho conserva las tres duraciones', (tester) async {
    await render(tester, 1400);
    await tester.enterText(valor('experiencia'), '19');
    tester.view.physicalSize = const Size(390, 1200);
    await tester.pumpAndSettle();
    expect(tester.widget<TextFormField>(valor('experiencia')).controller!.text, '19');
    expect(tester.widget<TextFormField>(valor('negocio')).controller!.text, '20');
    expect(tester.widget<TextFormField>(valor('ubicacion')).controller!.text, '22');
    comprobarAnchos(tester);
  });

  testWidgets('texto ampliado reduce columnas sin desbordar el formulario', (tester) async {
    await render(tester, 680, escala: 1.5);
    final e = tester.getTopLeft(grupo('experiencia'));
    final n = tester.getTopLeft(grupo('negocio'));
    expect(e.dx, closeTo(n.dx, 0.1));
    expect(n.dy, greaterThan(e.dy));
    expect(tester.takeException(), isNull);
  });
}
