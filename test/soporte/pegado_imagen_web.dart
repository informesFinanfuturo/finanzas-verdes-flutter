import 'dart:async';
import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:finanzas_verdes/utils/pegadoImagenWeb.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

final _png = base64Decode('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mP8/x8AAwMCAO+/lXkAAAAASUVORK5CYII=');

web.File _archivo(String tipo, {Uint8List? bytes}) => web.File(
  [(bytes ?? _png).toJS].toJS,
  'original.png',
  web.FilePropertyBag(type: tipo),
);

web.ClipboardEvent _pegar({List<web.File> archivos = const [], String? texto}) {
  final datos = web.DataTransfer();
  if (texto != null) datos.setData('text/plain', texto);
  for (final archivo in archivos) {
    datos.items.add(archivo);
  }
  final evento = web.ClipboardEvent('paste', web.ClipboardEventInit(
    clipboardData: datos,
    bubbles: true,
    cancelable: true,
  ));
  web.window.dispatchEvent(evento);
  return evento;
}

Future<void> _pausa() => Future<void>.delayed(const Duration(milliseconds: 80));

void registrarPruebas() {
  test('El texto normal no se cancela ni se convierte en archivo', () async {
    var recibidas = 0;
    final cancelar = escucharPegadoImagen(
      activo: () => true,
      onImagen: (_) async { recibidas++; },
      onError: (e) => fail(e),
    );
    addTearDown(cancelar);
    expect(_pegar(texto: 'observacion').defaultPrevented, isFalse);
    await _pausa();
    expect(recibidas, 0);
  });

  test('La imagen se recibe una sola vez con nombre, MIME y bytes', () async {
    final llegada = Completer<XFile>();
    var recibidas = 0;
    final cancelar = escucharPegadoImagen(
      activo: () => true,
      onImagen: (x) async { recibidas++; llegada.complete(x); },
      onError: (e) => fail(e),
    );
    addTearDown(cancelar);
    final evento = _pegar(archivos: [_archivo('image/png')], texto: 'texto asociado');
    expect(evento.defaultPrevented, isTrue);
    final imagen = await llegada.future.timeout(const Duration(seconds: 5));
    expect(imagen.name, matches(r'^captura_\d+\.png$'));
    expect(imagen.mimeType, 'image/png');
    expect(await imagen.readAsBytes(), orderedEquals(_png));
    await _pausa();
    expect(recibidas, 1);
  });

  test('Un editor inactivo no intercepta imagenes', () async {
    var recibidas = 0;
    final cancelar = escucharPegadoImagen(
      activo: () => false,
      onImagen: (_) async { recibidas++; },
      onError: (e) => fail(e),
    );
    addTearDown(cancelar);
    expect(_pegar(archivos: [_archivo('image/png')]).defaultPrevented, isFalse);
    await _pausa();
    expect(recibidas, 0);
  });

  test('Cerrar el editor elimina su escucha', () async {
    var recibidas = 0;
    final cancelar = escucharPegadoImagen(
      activo: () => true,
      onImagen: (_) async { recibidas++; },
      onError: (e) => fail(e),
    );
    cancelar();
    expect(_pegar(archivos: [_archivo('image/png')]).defaultPrevented, isFalse);
    await _pausa();
    expect(recibidas, 0);
  });

  test('La lectura asincrona se descarta si se abandona el editor', () async {
    var activo = true;
    var recibidas = 0;
    final cancelar = escucharPegadoImagen(
      activo: () => activo,
      onImagen: (_) async { recibidas++; },
      onError: (e) => fail(e),
    );
    addTearDown(cancelar);
    expect(_pegar(archivos: [_archivo('image/png')]).defaultPrevented, isTrue);
    activo = false;
    await _pausa();
    expect(recibidas, 0);
  });

  test('Un pegado multiple carga las imagenes secuencialmente', () async {
    final primera = Completer<void>();
    final liberar = Completer<void>();
    final segunda = Completer<void>();
    final extensiones = <String>[];
    final cancelar = escucharPegadoImagen(
      activo: () => true,
      onImagen: (imagen) async {
        extensiones.add(imagen.name.split('.').last);
        if (extensiones.length == 1) {
          primera.complete();
          await liberar.future;
        } else {
          segunda.complete();
        }
      },
      onError: (e) => fail(e),
    );
    addTearDown(() { if (!liberar.isCompleted) liberar.complete(); cancelar(); });
    expect(_pegar(archivos: [_archivo('image/png'), _archivo('image/jpeg')]).defaultPrevented, isTrue);
    await primera.future.timeout(const Duration(seconds: 5));
    expect(extensiones, ['png']);
    liberar.complete();
    await segunda.future.timeout(const Duration(seconds: 5));
    expect(extensiones, ['png', 'jpg']);
  });

  test('No se inicia una segunda carga mientras hay otra en curso', () async {
    final llegada = Completer<void>();
    final liberar = Completer<void>();
    final errores = <String>[];
    var recibidas = 0;
    final cancelar = escucharPegadoImagen(
      activo: () => true,
      onImagen: (_) async {
        recibidas++;
        llegada.complete();
        await liberar.future;
      },
      onError: errores.add,
    );
    addTearDown(() { if (!liberar.isCompleted) liberar.complete(); cancelar(); });
    _pegar(archivos: [_archivo('image/png')]);
    await llegada.future.timeout(const Duration(seconds: 5));
    expect(_pegar(archivos: [_archivo('image/png')]).defaultPrevented, isTrue);
    expect(recibidas, 1);
    expect(errores, hasLength(1));
    liberar.complete();
    await _pausa();
  });

  test('No acepta otros archivos ni formatos de imagen incompatibles', () async {
    var recibidas = 0;
    final errores = <String>[];
    final cancelar = escucharPegadoImagen(
      activo: () => true,
      onImagen: (_) async { recibidas++; },
      onError: errores.add,
    );
    addTearDown(cancelar);
    expect(_pegar(archivos: [_archivo('application/pdf')]).defaultPrevented, isFalse);
    expect(_pegar(archivos: [_archivo('image/svg+xml')]).defaultPrevented, isTrue);
    await _pausa();
    expect(recibidas, 0);
    expect(errores, hasLength(1));
  });
}
