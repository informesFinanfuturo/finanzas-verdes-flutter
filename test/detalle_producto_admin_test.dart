import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';
import 'package:finanzas_verdes/views/admin/widgets/detalleProductoAdmin.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final producto = <String, dynamic>{
    'id_item': 12, 'nombre': 'Producto de prueba', 'nombre_proveedor': 'Proveedor demo',
    'id_proveedor': 5, 'tipo_item': 'Neveras', 'descripcion': 'Descripción completa',
    'precio_base': '239000', 'disponible': false, 'estado': 'activo',
    'especificaciones': {'consumo': '10 kWh/mes', 'potencia_w': 120, 'valores': [0, false, null]},
    'imagenes': [], 'url_origen': 'https://lapipa.com/producto/prueba',
  };
  Widget host({
    required bool oscuro,
    required Future<Map<String, dynamic>> Function(int) consultar,
    Future<Uint8List> Function(int, int)? consultarImagen,
  }) {
    return MaterialApp(theme: oscuro ? ThemeData.dark() : ThemeData.light(),
      home: Scaffold(body: Builder(builder: (context) => TextButton(
        child: const Text('Abrir'), onPressed: () => showDialog<void>(context: context,
          builder: (_) => DetalleProductoAdmin(producto: producto,
            fondo: oscuro ? const Color(0xff202020) : Colors.white, acento: Colors.blue,
            cargarDetalle: consultar,
            cargarImagen: consultarImagen ?? ((_, __) async => Uint8List(0)))),
      ))));
  }
  for (final oscuro in [false, true]) {
    testWidgets('detalle consultable y opaco: tema oscuro=$oscuro', (tester) async {
      if (oscuro) {
        tester.view.physicalSize = const Size(360, 720);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
      }
      await tester.pumpWidget(host(oscuro: oscuro, consultar: (id) async {
        expect(id, 12); return producto;
      }));
      await tester.tap(find.text('Abrir')); await tester.pumpAndSettle();
      expect(find.text('Detalle del producto'), findsOneWidget);
      expect(find.text('Producto de prueba'), findsOneWidget);
      expect(find.text('No disponible'), findsOneWidget);
      expect(find.text('Descripción completa'), findsOneWidget);
      expect(find.text('10 kWh/mes'), findsOneWidget);
      expect(find.text('potencia w'), findsOneWidget);
      expect(find.text('120'), findsOneWidget);
      expect(tester.widget<Dialog>(find.byType(Dialog)).backgroundColor,
        oscuro ? const Color(0xff202020) : Colors.white);
      await tester.ensureVisible(find.text('Ver producto original'));
      await tester.pumpAndSettle();
      expect(find.text('No hay imágenes asociadas.'), findsOneWidget);
      await tester.tap(find.text('Cerrar')); await tester.pumpAndSettle();
      expect(find.text('Detalle del producto'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  }
  testWidgets('error de consulta conserva datos del listado y permite reintentar', (tester) async {
    int intentos = 0;
    await tester.pumpWidget(host(oscuro: false, consultar: (_) async {
      if (++intentos == 1) throw Exception('fallo simulado');
      return {...producto, 'descripcion': 'Dato actualizado'};
    }));
    await tester.tap(find.text('Abrir')); await tester.pumpAndSettle();
    expect(find.text('No se pudo consultar el detalle. Se muestra la información del listado.'), findsOneWidget);
    expect(find.text('Descripción completa'), findsOneWidget);
    await tester.ensureVisible(find.text('Reintentar'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Reintentar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Dato actualizado'), findsOneWidget);
    expect(find.text('Descripción completa'), findsNothing);
    expect(find.text('No se pudo consultar el detalle. Se muestra la información del listado.'), findsNothing);
    expect(intentos, 2);
  });

  const reintentarImagenKey = ValueKey('detalle-producto-reintentar-imagen');
  final productoConImagen = <String, dynamic>{
    ...producto,
    'imagenes': [{'id_archivo': 7, 'nombre_original': 'Equipo.png'}],
  };
  void prepararVistaImagen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1200, 1000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }
  Future<void> pulsarReintentarImagen(WidgetTester tester) async {
    final boton = find.byKey(reintentarImagenKey);
    expect(boton, findsOneWidget);
    await tester.ensureVisible(boton);
    await tester.pumpAndSettle();
    expect(boton.hitTestable(), findsOneWidget);
    await tester.tap(boton);
  }

  testWidgets('error de imagen permite reintentar sin exception de setState', (tester) async {
    prepararVistaImagen(tester);
    final solicitudes = <List<int>>[];
    await tester.pumpWidget(host(
      oscuro: false,
      consultar: (_) async => productoConImagen,
      consultarImagen: (id, archivo) async {
        solicitudes.add([id, archivo]);
        throw Exception('Imagen no disponible: fallo simulado');
      },
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(solicitudes, [[12, 7]]);
    expect(find.text('Reintentar imagen'), findsOneWidget);
    await pulsarReintentarImagen(tester);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(solicitudes, [[12, 7], [12, 7]]);
    expect(find.text('Reintentar imagen'), findsOneWidget);
    expect(find.text('Descripción completa'), findsOneWidget);
  });

  testWidgets('reintento de imagen recupera datos tras un fallo inmediato', (tester) async {
    prepararVistaImagen(tester);
    final solicitudes = <List<int>>[];
    final respuesta = Completer<Uint8List>();
    await tester.pumpWidget(host(
      oscuro: true,
      consultar: (_) async => productoConImagen,
      consultarImagen: (id, archivo) {
        solicitudes.add([id, archivo]);
        if (solicitudes.length == 1) {
          throw StateError('Fallo inmediato simulado');
        }
        return respuesta.future;
      },
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(solicitudes, [[12, 7]]);
    await pulsarReintentarImagen(tester);
    await tester.pump();
    expect(solicitudes, [[12, 7], [12, 7]]);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byKey(reintentarImagenKey), findsNothing);
    respuesta.complete(base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAIAAAACCAIAAAD91JpzAAAAFklEQVR4nGOUcOthYGBgYmBgYGBgAAAKrgDunR9sjwAAAABJRU5ErkJggg=='));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.byType(Image), findsOneWidget);
    expect(find.byKey(reintentarImagenKey), findsNothing);
    expect(find.text('Descripción completa'), findsOneWidget);
  });

  testWidgets('cerrar detalle durante descarga no actualiza un widget desmontado', (tester) async {
    prepararVistaImagen(tester);
    final respuesta = Completer<Uint8List>();
    await tester.pumpWidget(host(
      oscuro: false,
      consultar: (_) async => productoConImagen,
      consultarImagen: (_, __) => respuesta.future,
    ));
    await tester.tap(find.text('Abrir'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await tester.tap(find.byTooltip('Cerrar detalle'));
    await tester.pumpAndSettle();
    expect(find.text('Detalle del producto'), findsNothing);
    respuesta.completeError(StateError('Fallo despues de cerrar'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
