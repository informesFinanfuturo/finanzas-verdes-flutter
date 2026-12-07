import 'package:finanzas_verdes/utils/pegadoImagenNativo.dart';
import 'package:flutter_test/flutter_test.dart';

void registrarPruebas() {
  test('La plataforma nativa conserva el comportamiento anterior', () {
    var recibidas = 0;
    final cancelar = escucharPegadoImagen(
      activo: () => true,
      onImagen: (_) async { recibidas++; },
      onError: (_) { fail('No debe acceder al portapapeles nativo'); },
    );
    cancelar();
    expect(recibidas, 0);
  });
}
