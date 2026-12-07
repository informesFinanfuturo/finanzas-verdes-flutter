/// PostgreSQL row revision, transported as text to avoid numeric coercion.
String? parseEmpresaRevision(Object? value) {
  if (value is! String || !RegExp(r'^[1-9][0-9]{0,9}$').hasMatch(value)) {
    return null;
  }
  final number = int.tryParse(value);
  return number != null && number <= 4294967295 ? value : null;
}

/// Existing encrypted drafts compare their original functional snapshot.
/// The new transport metadata must not invalidate pre-existing drafts.
Map<String, dynamic> empresaDraftBaseline(Map<String, dynamic> data) =>
    Map<String, dynamic>.of(data)..remove('revision_empresa');
