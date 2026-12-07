import 'dart:async';
import 'dart:js_interop';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:web/web.dart' as web;

const _extensiones = <String, String>{
  'image/png': 'png',
  'image/jpeg': 'jpg',
  'image/gif': 'gif',
  'image/webp': 'webp',
};

/// Lee el evento real de pegar, sin consultar el portapapeles en segundo plano
/// ni solicitar permisos adicionales. El texto conserva el comportamiento nativo.
VoidCallback escucharPegadoImagen({
  required bool Function() activo,
  required Future<void> Function(XFile) onImagen,
  required ValueChanged<String> onError,
}) {
  var cerrado = false;
  var ocupado = false;

  Future<void> recibir(List<web.File> archivos) async {
    ocupado = true;
    try {
      // Una captura suele contener una sola imagen. Si el navegador entrega
      // varias, cargarlas en orden evita escrituras concurrentes.
      for (final archivo in archivos) {
        if (cerrado || !activo()) return;
        final extension = _extensiones[archivo.type.toLowerCase()];
        if (extension == null) {
          onError('Formato de imagen no compatible.');
          continue;
        }
        final buffer = await archivo.arrayBuffer().toDart;
        if (cerrado || !activo()) return;
        final bytes = buffer.toDart.asUint8List();
        if (bytes.isEmpty) {
          onError('No fue posible leer la imagen.');
          continue;
        }
        final imagen = XFile.fromData(
          bytes,
          name: 'captura_${DateTime.now().microsecondsSinceEpoch}.$extension',
          mimeType: archivo.type.toLowerCase(),
          length: bytes.length,
        );
        await onImagen(imagen);
      }
    } catch (_) {
      if (!cerrado && activo()) {
        onError('No fue posible adjuntar la imagen.');
      }
    } finally {
      ocupado = false;
    }
  }

  void alPegar(web.Event evento) {
    if (cerrado || !activo() || evento.defaultPrevented) return;
    final datos = (evento as web.ClipboardEvent).clipboardData;
    if (datos == null) return;
    final archivos = <web.File>[];
    // getAsFile se ejecuta dentro del evento; despues el navegador protege
    // el contenido del portapapeles.
    for (var i = 0; i < datos.items.length; i++) {
      final item = datos.items[i];
      if (item.kind != 'file' || !item.type.toLowerCase().startsWith('image/')) {
        continue;
      }
      final archivo = item.getAsFile();
      if (archivo != null) archivos.add(archivo);
    }
    if (archivos.isEmpty) {
      for (var i = 0; i < datos.files.length; i++) {
        final archivo = datos.files.item(i);
        if (archivo != null && archivo.type.toLowerCase().startsWith('image/')) {
          archivos.add(archivo);
        }
      }
    }
    if (archivos.isEmpty) return;
    // No insertar texto o HTML asociado a una imagen en el campo activo.
    evento.preventDefault();
    evento.stopPropagation();
    if (ocupado) {
      onError('Espera a que termine la carga de la imagen anterior.');
      return;
    }
    unawaited(recibir(archivos));
  }

  final listener = alPegar.toJS;
  web.window.addEventListener('paste', listener, true.toJS);
  return () {
    cerrado = true;
    web.window.removeEventListener('paste', listener, true.toJS);
  };
}
