import 'package:finanzas_verdes/models/api/activoApi.dart';
import 'package:get/get.dart';

/// Mantiene las solicitudes activas mientras el proceso de la aplicación sigue vivo.
/// La continuidad después de cerrar la aplicación requiere una cola persistente del servidor.
class AnalisisActivoSegundoPlano {
  static final Map<int, Future<void>> _enCurso = {};
  static final Map<int, String> _estados = {};

  static String estado(int idActivo) => _estados[idActivo] ?? 'sin iniciar';

  static void iniciar({
    required int idActivo,
    required String revisionRegistro,
    Future<void> Function()? alFinalizar,
  }) {
    if (_enCurso.containsKey(idActivo)) return;
    _estados[idActivo] = 'analizando';
    final trabajo = _procesar(idActivo, revisionRegistro, alFinalizar);
    _enCurso[idActivo] = trabajo;
  }

  static Future<void> _procesar(int idActivo, String revisionRegistro,
      Future<void> Function()? alFinalizar) async {
    try {
      await analizarActivoApi(idActivo: idActivo,
        revisionRegistro: revisionRegistro, mostrarCarga: false);
      // Una respuesta HTTP 200 no significa identificacion guardada.
      // Releer lo persistido antes de comunicar el resultado al asesor.
      final guardado = await getActivoApi(idActivo: idActivo);
      final idGuardado = int.tryParse('${guardado['id_activo'] ?? ''}');
      final fotos = guardado['imagenes'];
      if (idGuardado != idActivo || fotos is! List || fotos.isEmpty) {
        throw StateError('No se pudo verificar el activo y sus fotos en el servidor.');
      }
      final nombre = '${guardado['nombre'] ?? ''}'.trim();
      final tipo = '${guardado['tipo'] ?? ''}'.trim();
      final identificado = nombre.isNotEmpty && tipo.isNotEmpty &&
          nombre != 'Pendiente de identificar' &&
          tipo != 'Pendiente de identificar';
      _estados[idActivo] = identificado ? 'completado' : 'pendiente de revisión';
      Get.snackbar(
        identificado ? 'Identificación guardada' : 'Identificación pendiente',
        identificado
            ? 'Activo $idActivo identificado y confirmado en el servidor.'
            : 'Activo $idActivo y fotos guardados. La IA no pudo completar nombre y categoría.',
      );
    } catch (e) {
      _estados[idActivo] = 'fallido';
      Get.snackbar('Análisis pendiente', 'Activo $idActivo: $e');
    } finally {
      _enCurso.remove(idActivo);
      try { await alFinalizar?.call(); } catch (_) {}
    }
  }
}
