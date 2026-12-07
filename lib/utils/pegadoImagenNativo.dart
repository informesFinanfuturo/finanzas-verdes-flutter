import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';

VoidCallback escucharPegadoImagen({
  required bool Function() activo,
  required Future<void> Function(XFile) onImagen,
  required ValueChanged<String> onError,
}) => () {};
