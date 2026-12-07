import 'empresa_revision.dart';

/// A gallery refresh must not silently rebase the original form revision.
class RegistroRevision {
  String? _value;
  String get requiredValue => _value ??
      (throw StateError('No se pudo verificar la versión del registro. Vuelve a abrirlo antes de guardar.'));
  void capture(Object? value) { _value = parseEmpresaRevision(value); }
}
