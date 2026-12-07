import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:image_picker/image_picker.dart';

import 'pegadoImagenNativo.dart'
    if (dart.library.js_interop) 'pegadoImagenWeb.dart' as plataforma;

/// Recibe las imagenes pegadas exclusivamente en el editor con foco.
/// No modifica el arbol visual ni las acciones de pegado de texto.
class PegadoImagenEditor extends StatefulWidget {
  const PegadoImagenEditor({
    super.key,
    required this.activo,
    required this.onImagen,
    required this.onError,
    required this.child,
  });

  final bool Function() activo;
  final Future<void> Function(XFile) onImagen;
  final ValueChanged<String> onError;
  final Widget child;

  @override
  State<PegadoImagenEditor> createState() => _PegadoImagenEditorState();
}

class _PegadoImagenEditorState extends State<PegadoImagenEditor> {
  final _foco = FocusScopeNode(debugLabel: 'Editor de evidencia');
  VoidCallback? _cancelar;

  bool _puedeRecibir() => mounted &&
      _foco.hasFocus &&
      (ModalRoute.of(context)?.isCurrent ?? true) &&
      widget.activo();

  @override
  void initState() {
    super.initState();
    if (kIsWeb) {
      _cancelar = plataforma.escucharPegadoImagen(
        activo: _puedeRecibir,
        onImagen: (imagen) => widget.onImagen(imagen),
        onError: (mensaje) {
          if (mounted && widget.activo()) widget.onError(mensaje);
        },
      );
    }
  }

  @override
  void dispose() {
    _cancelar?.call();
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kIsWeb) return widget.child;
    return FocusScope(
      node: _foco,
      autofocus: true,
      child: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: (_) {
          if (!_foco.hasFocus) _foco.requestFocus();
        },
        child: widget.child,
      ),
    );
  }
}
