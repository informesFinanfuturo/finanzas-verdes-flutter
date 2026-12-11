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
      _estados[idActivo] = 'completado';
      Get.snackbar('Análisis completado', 'Activo $idActivo listo para revisar.');
    } catch (e) {
      _estados[idActivo] = 'fallido';
      Get.snackbar('Análisis pendiente', 'Activo $idActivo: $e');
    } finally {
      _enCurso.remove(idActivo);
      try { await alFinalizar?.call(); } catch (_) {}
    }
  }
}
