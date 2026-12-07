import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/controllers/ClientController.dart';
import 'package:finanzas_verdes/main.dart';
import 'package:finanzas_verdes/models/api/ambientalApi.dart';
import 'package:finanzas_verdes/views/asesor/client/fve/inventarioVerdePanel.dart';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:get/get.dart';

// Se conserva el nombre de la clase para no modificar el dashboard.
class VisitaAmbientalAsesor extends StatefulWidget {
  const VisitaAmbientalAsesor({super.key});

  @override
  State<VisitaAmbientalAsesor> createState() =>
      _VisitaAmbientalAsesorState();
}

class _PasoAmbiental {
  final int bloque;
  final String tipo; // pregunta, inventario, puntaje o resumen
  final Map<String, dynamic>? pregunta;

  const _PasoAmbiental(this.bloque, this.tipo, [this.pregunta]);
}

class _VisitaAmbientalAsesorState extends State<VisitaAmbientalAsesor> {
  final cliente = Get.find<ClientController>();
  final comentarioGeneral = TextEditingController();
  final desplazamiento = ScrollController();
  final Map<String, TextEditingController> comentarios = {};
  final Map<String, TextEditingController> justificaciones = {
    for (final b in ['1', '3', '4', '5']) b: TextEditingController(),
  };

  static const nombresBloques = <int, String>{
    1: 'Agua y energía',
    2: 'Inventario de activos',
    3: 'Economía circular y residuos',
    4: 'Huella de carbono',
    5: 'Contexto normativo',
    6: 'Contexto estratégico',
  };

  // Numeracion consecutiva en la interfaz; los IDs originales se conservan en BD.
  bool get esV3 => formulario?['codigo'] == 'HORECA-V3';
  static const nombresBloquesV3 = <int, String>{
    1: 'Agua y energía', 2: 'Inventario de activos',
    3: 'Residuos y equipos retirados', 4: 'Conocimiento de su gasto',
    5: 'Soportes de entrega de residuos', 6: 'Contexto (opcional)',
  };
  Map<int, String> get nombresActuales => esV3 ? nombresBloquesV3 : nombresBloques;
  int numeroVisibleBloque(int bloque) =>
      !esV3 && bloque >= 3 && bloque <= 6 ? bloque - 1 : bloque;
  String numeroPregunta(Map<String, dynamic> p) => '${p['criterio'] ?? p['numero']}';
  static String etiquetaVersion(dynamic codigo) => codigo == 'HORECA-V3' ? 'V3' : '${codigo ?? 'Anterior'}';
  static String notaTexto(num? nota) => nota == null ? 'No aplica' : '${nota.toStringAsFixed(nota == nota.roundToDouble() ? 0 : 1)} / 5';
  static Color colorNota(num n) => n < 2 ? Colors.red.shade700 : n < 3.5 ? Colors.amber.shade800 : Colors.green.shade700;


  static const descripcionesPuntaje = <String>[
    'Sin información / no aplica',
    'No implementado',
    'Básico o informal',
    'En implementación',
    'Gestionado y medido',
    'Optimizado / mejora continua',
  ];

  // Descripciones de la escala oficial de la Guia HORECA (pagina 3).
  static const detallesPuntaje = <String>[
    'No se evalua o no existe informacion suficiente.',
    'No existe una practica, control o evidencia.',
    'Existe una practica aislada, sin metodo ni medicion.',
    'Hay acciones definidas, responsables o evidencias parciales.',
    'Se aplica consistentemente y se mide el resultado.',
    'Esta integrado al negocio, genera ahorro y mejora continua.',
  ];

  Map<String, dynamic>? formulario;
  Map<String, dynamic>? evaluacion;
  // Perfil independiente del cuestionario que se esta editando.
  // Siempre se recupera desde la ultima evaluacion guardada en PostgreSQL.
  Map<String, dynamic>? perfilGuardado;
  String? errorPerfil;
  final Map<String, dynamic> respuestas = {};
  final Map<String, num?> puntajes = {};
  final Map<int, List<Map<String, dynamic>>> referenciasHistoricas = {};
  List<Map<String, dynamic>> historial = [];
  List<Map<String, dynamic>> activos = [];

  int? idEvaluacion;
  int pasoActual = 0;
  bool cargando = true;
  bool guardando = false;
  bool cambios = false;
  bool finalizada = false;
  bool viendoHistorial = false;
  bool viendoPerfil = false;
  bool viendoInventario = false;

  int? get idMipyme => int.tryParse(
        '${cliente.Client['mipyme']?['id_mipyme'] ?? ''}',
      );

  List<Map<String, dynamic>> get preguntas {
    final lista = (formulario?['preguntas'] as List<dynamic>? ?? [])
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    lista.sort((a, b) => (a['numero'] as num).compareTo(b['numero'] as num));
    return lista;
  }

  List<_PasoAmbiental> get pasos {
    final resultado = <_PasoAmbiental>[];
    for (var bloque = 1; bloque <= 6; bloque++) {
      // Bloque 2: inventario en pestana independiente, no una pregunta.
      if (bloque == 2) continue;
      for (final p in preguntas.where((p) => p['bloque'] == bloque)) {
        resultado.add(_PasoAmbiental(bloque, 'pregunta', p));
      }
      if ([1, 3, 4, 5].contains(bloque)) {
        resultado.add(_PasoAmbiental(bloque, 'puntaje'));
      }
    }
    resultado.add(const _PasoAmbiental(0, 'resumen'));
    return resultado;
  }

  int get totalObligatorias => preguntas
      .where((p) => p['opcional'] != true && p['tipo'] != 'informativa')
      .length;

  int get respondidasObligatorias => preguntas.where((p) {
        if (p['opcional'] == true || p['tipo'] == 'informativa') {
          return false;
        }
        return respuestaCompleta(p);
      }).length;

  Map<String, num?> get calificaciones {
    if (!esV3 || finalizada) return puntajes;
    final resultado = <String, num?>{};
    for (final b in [1, 3, 4, 5]) {
      final ps = preguntas.where((p) => p['bloque'] == b).toList();
      final vs = ps.map((p) => valorDe('${p['numero']}')).toList();
      if (ps.length != 5 || vs.any((v) => !['Sí', 'No', 'No aplica'].contains(v))) continue;
      final aplicables = vs.where((v) => v != 'No aplica').length;
      final positivos = vs.where((v) => v == 'Sí').length;
      resultado['$b'] = aplicables == 0 ? null : (50 * positivos / aplicables).round() / 10;
    }
    return resultado;
  }

  double? get ad07 {
    if (finalizada && evaluacion != null) return double.tryParse('${evaluacion!['indice_ad07'] ?? ''}');
    final notas = calificaciones;
    if (![1, 3, 4, 5].every((b) => notas.containsKey('$b'))) return null;
    final valores = notas.values.whereType<num>().toList();
    if (valores.isEmpty) return null;
    return (valores.fold<num>(0, (a, b) => a + b) / valores.length * 100).round() / 100;
  }

  @override
  void initState() {
    super.initState();
    cargar();
  }

  @override
  void dispose() {
    for (final c in comentarios.values) {
      c.dispose();
    }
    for (final c in justificaciones.values) {
      c.dispose();
    }
    comentarioGeneral.dispose();
    desplazamiento.dispose();
    if (cambios) controller.hasUnsavedChanges.value = false;
    super.dispose();
  }

  void avisar(Object mensaje) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('$mensaje'.replaceFirst('Exception: ', ''))),
    );
  }

  void marcarCambio() {
    if (finalizada) return;
    setState(() => cambios = true);
    controller.hasUnsavedChanges.value = true;
  }

  void prepararControladores(Map<String, dynamic> f) {
    for (final item in (f['preguntas'] as List<dynamic>? ?? [])) {
      final k = '${(item as Map)['numero']}';
      comentarios.putIfAbsent(k, () => TextEditingController());
    }
  }

  void irAPaso(int indice) {
    if (indice < 0 || indice >= pasos.length) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      viendoHistorial = false;
      viendoPerfil = false;
      viendoInventario = false;
      pasoActual = indice;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && desplazamiento.hasClients) desplazamiento.jumpTo(0);
    });
  }

  void seleccionarVista(String vista) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      viendoHistorial = vista == 'historial';
      viendoPerfil = vista == 'perfil';
      viendoInventario = vista == 'inventario';
    });
    // Actualizar desde PostgreSQL al abrir el perfil, sin alterar
    // las respuestas ni los puntajes del cuestionario en edicion.
    if (vista == 'perfil' && !cargando && !guardando) {
      refrescarHistorial();
    }
  }

  // La ultima evaluacion FINALIZADA tiene prioridad frente a borradores.
  // Solo cuando no hay finalizadas se muestra el ultimo borrador guardado.
  Map<String, dynamic>? elegirUltimaEvaluacion(
      List<Map<String, dynamic>> registros) {
    if (registros.isEmpty) return null;
    final finalizadas = registros
        .where((e) => e['estado'] == 'finalizada')
        .toList();
    final candidatas = finalizadas.isNotEmpty ? finalizadas : registros.toList();
    candidatas.sort((a, b) {
      DateTime? fecha(Map<String, dynamic> e) {
        final valor = e['estado'] == 'finalizada'
            ? (e['finalized_at'] ?? e['created_at'])
            : e['created_at'];
        return DateTime.tryParse('${valor ?? ''}');
      }
      final tA = fecha(a)?.millisecondsSinceEpoch ?? 0;
      final tB = fecha(b)?.millisecondsSinceEpoch ?? 0;
      final porFecha = tB.compareTo(tA);
      if (porFecha != 0) return porFecha;
      final idA = int.tryParse('${a['id_evaluacion']}') ?? 0;
      final idB = int.tryParse('${b['id_evaluacion']}') ?? 0;
      return idB.compareTo(idA);
    });
    return candidatas.first;
  }

  Future<Map<String, dynamic>?> leerUltimoPerfil(
      List<Map<String, dynamic>> registros) async {
    final ultima = elegirUltimaEvaluacion(registros);
    if (ultima == null) return null;
    final id = int.tryParse('${ultima['id_evaluacion']}');
    if (id == null) return null;
    final detalle = await AmbientalApi.obtener(id);
    return Map<String, dynamic>.from(detalle['evaluacion'] as Map);
  }

  void irABloque(int bloque) {
    final indice = pasos.indexWhere((p) => p.bloque == bloque);
    if (indice >= 0) irAPaso(indice);
  }

  Future<void> cargarReferenciasHistoricas() async {
    if (!esV3 || historial.isEmpty) return;
    final anteriores = historial.where((e) => e['estado'] == 'finalizada' && e['version_formulario'] != 'HORECA-V3').toList();
    final ultima = elegirUltimaEvaluacion(anteriores);
    if (ultima == null) return;
    try {
      final id = int.tryParse('${ultima['id_evaluacion']}');
      if (id == null) return;
      final detalle = await AmbientalApi.obtener(id);
      final anterior = Map<String, dynamic>.from(detalle['evaluacion'] as Map);
      final f = await AmbientalApi.formulario(codigo: '${anterior['version_formulario']}');
      final ps = (f['formulario']['preguntas'] as List<dynamic>);
      if (ps.length != 16 || !mounted || !esV3 || finalizada) return;
      final rs = Map<String, dynamic>.from(anterior['respuestas'] ?? {});
      // Criterios relacionados, no equivalencias de puntuación ni respuestas nuevas.
      const mapa = <int, List<int>>{1:[1,4], 2:[5], 3:[2], 6:[7], 8:[8], 16:[8], 21:[14], 22:[15], 23:[16]};
      final salida = <int, List<Map<String,dynamic>>>{};
      for (final entry in mapa.entries) {
        for (final p in ps) {
          final n = int.tryParse('${p['numero']}');
          if (!entry.value.contains(n)) continue;
          final raw = rs['$n'];
          final valor = raw is Map ? raw['valor'] : raw;
          if (valor == null || (valor is List && valor.isEmpty) || '$valor'.trim().isEmpty) continue;
          salida.putIfAbsent(entry.key, () => []).add({'texto': p['texto'], 'respuesta': valor is List ? valor.join(', ') : '$valor'});
        }
      }
      if (mounted && esV3 && !finalizada) setState(() { referenciasHistoricas.clear(); referenciasHistoricas.addAll(salida); });
    } catch (_) { /* El historial se conserva y sigue disponible desde su pestaña. */ }
  }

  Future<void> cargar() async {
    final empresa = idMipyme;
    if (empresa == null) {
      if (mounted) setState(() => cargando = false);
      return;
    }
    setState(() => cargando = true);
    try {
      final f = await AmbientalApi.formulario();
      final h = await AmbientalApi.listar(empresa);
      final nuevasEvaluaciones = (h['evaluaciones'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      Map<String, dynamic>? ultimoPerfil;
      String? errorRecuperacion;
      try {
        ultimoPerfil = await leerUltimoPerfil(nuevasEvaluaciones);
      } catch (_) {
        errorRecuperacion = 'No fue posible recuperar el último perfil guardado.';
      }
      if (!mounted) return;
      final form = Map<String, dynamic>.from(f['formulario'] as Map);
      prepararControladores(form);
      setState(() {
        formulario = form;
        historial = nuevasEvaluaciones;
        perfilGuardado = ultimoPerfil;
        errorPerfil = errorRecuperacion;
        activos = (h['activos'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        cargando = false;
      });
      await cargarReferenciasHistoricas();
    } catch (e) {
      if (mounted) setState(() => cargando = false);
      avisar(e);
    }
  }

  Future<bool> puedeDescartar() async {
    if (!cambios) return true;
    return await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Cambios sin guardar'),
            content: const Text(
              'Tienes respuestas pendientes de guardar. '
              '¿Quieres descartarlas?',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancelar'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Descartar'),
              ),
            ],
          ),
        ) ??
        false;
  }

  Future<void> nuevaEvaluacion() async {
    if (!await puedeDescartar() || !mounted) return;
    try {
      final f = await AmbientalApi.formulario();
      if (!mounted) return;
      final form = Map<String, dynamic>.from(f['formulario'] as Map);
      prepararControladores(form);
      setState(() {
        formulario = form;
        referenciasHistoricas.clear();
        evaluacion = null;
        idEvaluacion = null;
        pasoActual = 0;
        viendoHistorial = false;
        viendoPerfil = false;
        viendoInventario = false;
        finalizada = false;
        respuestas.clear();
        puntajes.clear();
        for (final c in justificaciones.values) {
          c.clear();
        }
        comentarioGeneral.clear();
        for (final c in comentarios.values) {
          c.clear();
        }
        cambios = false;
        controller.hasUnsavedChanges.value = false;
      });
      await cargarReferenciasHistoricas();
    } catch (e) {
      avisar(e);
    }
  }

  Future<void> abrirEvaluacion(int id) async {
    if (!await puedeDescartar() || !mounted) return;
    setState(() => cargando = true);
    try {
      final r = await AmbientalApi.obtener(id);
      final e = Map<String, dynamic>.from(r['evaluacion'] as Map);
      final codigo = '${e['version_formulario']}';
      Map<String, dynamic> form = formulario!;
      if (form['codigo'] != codigo) {
        final anterior = await AmbientalApi.formulario(codigo: codigo);
        form = Map<String, dynamic>.from(anterior['formulario'] as Map);
      }
      if (!mounted) return;
      prepararControladores(form);
      setState(() {
        formulario = form;
        referenciasHistoricas.clear();
        evaluacion = e;
        idEvaluacion = id;
        finalizada = e['estado'] == 'finalizada';
        viendoHistorial = false;
        viendoPerfil = false;
        viendoInventario = false;
        pasoActual = 0;
        respuestas.clear();
        for (final c in comentarios.values) {
          c.clear();
        }
        final guardadas = Map<String, dynamic>.from(e['respuestas'] ?? {});
        for (final p in preguntas) {
          final k = '${p['numero']}';
          final original = guardadas[k];
          if (original is Map) {
            respuestas[k] = Map<String, dynamic>.from(original);
            comentarios[k]!.text = '${original['observacion'] ?? ''}';
          } else if (original is String) {
            // Lectura de registros creados antes del formulario estructurado.
            respuestas[k] = {'valor': null, 'observacion': original};
            comentarios[k]!.text = original;
          }
        }
        puntajes.clear();
        final guardados = Map<String, dynamic>.from(e['puntajes'] ?? {});
        for (final k in ['1', '3', '4', '5']) {
          if (guardados[k] is num) puntajes[k] = guardados[k] as num;
          else if (esV3 && guardados.containsKey(k) && guardados[k] == null) puntajes[k] = null;
        }
        final notasGuardadas = Map<String, dynamic>.from(
          e['justificaciones_bloques'] is Map
              ? e['justificaciones_bloques'] as Map
              : <String, dynamic>{},
        );
        for (final b in ['1', '3', '4', '5']) {
          justificaciones[b]!.text = '${notasGuardadas[b] ?? ''}';
        }
        comentarioGeneral.text = '${e['observacion_general'] ?? ''}';
        cambios = false;
        controller.hasUnsavedChanges.value = false;
        cargando = false;
      });
      await cargarReferenciasHistoricas();
    } catch (e) {
      if (mounted) setState(() => cargando = false);
      avisar(e);
    }
  }

  dynamic valorDe(String k) =>
      respuestas[k] is Map ? respuestas[k]['valor'] : null;

  void cambiarValor(String k, dynamic valor) {
    if (finalizada) return;
    setState(() {
      final anterior = Map<String, dynamic>.from(respuestas[k] ?? {});
      anterior['valor'] = valor;
      respuestas[k] = anterior;
    });
    marcarCambio();
  }

  bool respuestaCompleta(Map<String, dynamic> p) {
    final valor = valorDe('${p['numero']}');
    if (p['tipo'] == 'informativa') return true;
    if (p['tipo'] == 'multiple') return valor is List && valor.isNotEmpty;
    return valor is String && valor.trim().isNotEmpty;
  }

  Map<String, dynamic> respuestasParaGuardar() {
    final resultado = <String, dynamic>{};
    for (final p in preguntas) {
      final k = '${p['numero']}';
      final valor = valorDe(k);
      final nota = comentarios[k]?.text.trim() ?? '';
      if (valor != null || nota.isNotEmpty) {
        resultado[k] = {'valor': valor, 'observacion': nota};
      }
    }
    return resultado;
  }

  Map<String, String> justificacionesParaGuardar() => {
    for (final entry in justificaciones.entries)
      if (entry.value.text.trim().isNotEmpty) entry.key: entry.value.text.trim(),
  };

  int? get primerPendiente {
    final lista = pasos;
    for (var i = 0; i < lista.length; i++) {
      final paso = lista[i];
      if (paso.tipo == 'pregunta') {
        final p = paso.pregunta!;
        if (p['opcional'] != true &&
            p['tipo'] != 'informativa' &&
            !respuestaCompleta(p)) {
          return i;
        }
      }
      if (!esV3 && paso.tipo == 'puntaje' && !puntajes.containsKey('${paso.bloque}')) {
        return i;
      }
    }
    return null;
  }

  Future<void> guardar(bool finalizar) async {
    if (guardando || finalizada || idMipyme == null) return;
    if (finalizar) {
      final pendiente = primerPendiente;
      if (pendiente != null) {
        final paso = pasos[pendiente];
        avisar(paso.tipo == 'puntaje'
            ? 'Falta la calificación del bloque ${numeroVisibleBloque(paso.bloque)}.'
            : 'Falta responder la pregunta ${paso.pregunta!['numero']}.');
        irAPaso(pendiente);
        return;
      }
      final confirmado = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Finalizar evaluación'),
          content: const Text(
            'La evaluación quedará en el historial en modo de solo lectura. '
            'No será posible modificarla después.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Revisar'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Finalizar'),
            ),
          ],
        ),
      );
      if (confirmado != true) return;
    }
    if (!mounted) return;
    setState(() => guardando = true);
    try {
      final r = await AmbientalApi.guardar(
        idMipyme: idMipyme!,
        idEvaluacion: idEvaluacion,
        respuestas: respuestasParaGuardar(),
        puntajes: Map<String, num?>.from(calificaciones),
        versionFormulario: '${formulario!['codigo']}',
        justificaciones: justificacionesParaGuardar(),
        observacion: comentarioGeneral.text.trim(),
        finalizar: finalizar,
      );
      if (!mounted) return;
      setState(() {
        evaluacion = Map<String, dynamic>.from(r['evaluacion'] as Map);
        idEvaluacion = int.tryParse('${evaluacion!['id_evaluacion']}');
        finalizada = evaluacion!['estado'] == 'finalizada';
        if (esV3) {
          puntajes.clear();
          final guardados = Map<String, dynamic>.from(evaluacion!['puntajes'] ?? {});
          for (final k in ['1', '3', '4', '5']) {
            if (guardados[k] is num) puntajes[k] = guardados[k] as num;
            else if (guardados.containsKey(k) && guardados[k] == null) puntajes[k] = null;
          }
        }
        // El perfil solo muestra resultados efectivamente guardados.
        // Un nuevo borrador no sustituye un cierre anterior.
        if (finalizada ||
            perfilGuardado == null ||
            perfilGuardado!['estado'] != 'finalizada') {
          perfilGuardado = evaluacion;
          errorPerfil = null;
        }
        cambios = false;
        controller.hasUnsavedChanges.value = false;
      });
      // El guardado ya se completó; si falla esta segunda consulta
      // no se debe mostrar un falso error de guardado.
      try {
        final h = await AmbientalApi.listar(idMipyme!);
        final nuevosRegistros = (h['evaluaciones'] as List<dynamic>? ?? [])
            .map((e) => Map<String, dynamic>.from(e as Map))
            .toList();
        final ultimoPerfil = await leerUltimoPerfil(nuevosRegistros);
        if (mounted) {
          setState(() {
            historial = nuevosRegistros;
            perfilGuardado = ultimoPerfil;
            errorPerfil = null;
            activos = (h['activos'] as List<dynamic>? ?? [])
                .map((e) => Map<String, dynamic>.from(e as Map))
                .toList();
          });
        }
        avisar(finalizar ? 'Evaluación finalizada correctamente' : 'Borrador guardado');
      } catch (_) {
        avisar('Se guardó correctamente; actualiza el historial para verlo.');
      }
    } catch (e) {
      avisar(e);
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  String fechaCorta(dynamic valor) {
    final s = '$valor';
    return s.length >= 10 ? s.substring(0, 10) : s;
  }

  BoxDecoration tarjeta({bool seleccionada = false}) => BoxDecoration(
        color: seleccionada
            ? Global.primary.withOpacity(0.10)
            : Theme.of(context).colorScheme.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: seleccionada
              ? Global.primary
              : Global.text.withOpacity(0.13),
          width: seleccionada ? 2 : 1,
        ),
      );

  Widget opcion({
    required String letra,
    required String texto,
    required bool seleccionada,
    required bool multiple,
    required VoidCallback? alPulsar,
  }) {
    final esquema = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: seleccionada
            ? esquema.primary.withOpacity(0.055)
            : esquema.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(
            color: seleccionada
                ? esquema.primary
                : esquema.outline.withOpacity(0.26),
            width: seleccionada ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: alPulsar,
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
            child: Row(
              children: [
                SizedBox(
                  width: 28,
                  child: Text(
                    letra,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: esquema.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    texto,
                    style: TextStyle(
                      fontSize: 14.5,
                      fontWeight: seleccionada
                          ? FontWeight.w600
                          : FontWeight.w400,
                      color: esquema.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Icon(
                  multiple
                      ? (seleccionada
                          ? Icons.check_box_rounded
                          : Icons.check_box_outline_blank_rounded)
                      : (seleccionada
                          ? Icons.radio_button_checked_rounded
                          : Icons.radio_button_unchecked_rounded),
                  size: 21,
                  color: seleccionada
                      ? esquema.primary
                      : esquema.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget cajaInfo(String texto, {IconData icono = Icons.info_outline}) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Global.primary.withOpacity(0.07),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Global.primary.withOpacity(0.18)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icono, color: Global.primary),
          const SizedBox(width: 12),
          Expanded(child: Text(texto, style: TextStyle(color: Global.text))),
        ],
      ),
    );
  }

  Widget preguntaActual(Map<String, dynamic> p) {
    final numero = '${p['numero']}';
    final tipo = '${p['tipo']}';
    final opciones = List<String>.from(p['opciones'] as List<dynamic>? ?? []);
    final valor = valorDe(numero);
    final multiple = tipo == 'multiple';
    final informativa = tipo == 'informativa';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${esV3 ? 'CRITERIO ${numeroPregunta(p)}' : 'PREGUNTA $numero DE ${preguntas.length}'}  ·  ${p['opcional'] == true ? 'OPCIONAL' : informativa ? 'VERIFICACIÓN' : 'OBLIGATORIA'}',
          style: TextStyle(color: Global.primary, fontWeight: FontWeight.w700, fontSize: 12),
        ),
        const SizedBox(height: 12),
        Text(
          '${p['texto']}',
          style: TextStyle(color: Global.text, fontSize: MediaQuery.sizeOf(context).width < 600 ? 19 : 22, fontWeight: FontWeight.w600, height: 1.32),
        ),
        const SizedBox(height: 12),
        Text(
          informativa
              ? 'Información de verificación'
              : multiple
                  ? 'Puedes marcar varias respuestas.'
                  : 'Selecciona una opción.',
          style: TextStyle(color: Global.textSecondary),
        ),
        if (esV3 && referenciasHistoricas.containsKey(int.tryParse(numero)))
          ExpansionTile(
            title: const Text('Referencia de evaluación anterior'),
            children: [
              for (final ref in referenciasHistoricas[int.parse(numero)]!)
                ListTile(title: Text('${ref['texto']}'), subtitle: Text('${ref['respuesta']}')),
              const ListTile(subtitle: Text('Confirma la situación actual antes de responder.')),
            ],
          ),
        const SizedBox(height: 22),
        if (informativa)
          cajaInfo(
            'La verificación DNSH se realizará por cada activo realmente financiado. '
            'Este cuestionario no certifica el cumplimiento.',
          )
        else
          for (var i = 0; i < opciones.length; i++)
            opcion(
              letra: String.fromCharCode(65 + i),
              texto: opciones[i],
              seleccionada: multiple
                  ? (valor is List && valor.contains(opciones[i]))
                  : valor == opciones[i],
              multiple: multiple,
              alPulsar: finalizada
                  ? null
                  : () {
                      if (!multiple) {
                        cambiarValor(numero, opciones[i]);
                        return;
                      }
                      final seleccionadas = valor is List
                          ? List<String>.from(valor)
                          : <String>[];
                      final elegida = opciones[i];
                      if (elegida == 'No identifica') {
                        cambiarValor(numero, seleccionadas.contains(elegida)
                            ? <String>[]
                            : <String>[elegida]);
                        return;
                      }
                      seleccionadas.remove('No identifica');
                      if (seleccionadas.contains(elegida)) {
                        seleccionadas.remove(elegida);
                      } else {
                        seleccionadas.add(elegida);
                      }
                      cambiarValor(numero, seleccionadas);
                    },
            ),
        const SizedBox(height: 18),
        TextField(
          key: ValueKey('observacion_${formulario?['codigo']}_$numero'),
          controller: comentarios[numero],
          readOnly: finalizada,
          maxLines: 2,
          maxLength: 2000,
          onChanged: (_) => marcarCambio(),
          decoration: InputDecoration(
            labelText: 'Observación (opcional)',
            hintText: 'Detalle adicional, si es necesario',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
      ],
    );
  }

  Widget calificacionV3(int bloque) {
    final notas = calificaciones;
    final nota = notas['$bloque'];
    final ps = preguntas.where((p) => p['bloque'] == bloque);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('RESULTADO DEL BLOQUE $bloque', style: TextStyle(color: Global.primary, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      Text(nombresActuales[bloque]!, style: TextStyle(color: Global.text, fontSize: 22, fontWeight: FontWeight.w700)),
      const SizedBox(height: 12),
      Text(!notas.containsKey('$bloque') ? 'Pendiente de completar' : nota == null ? 'No aplica' : '${nota.toStringAsFixed(1)} / 5',
        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w700, color: nota == null ? Global.textSecondary : colorNota(nota))),
      const SizedBox(height: 10),
      for (final p in ps)
        ListTile(contentPadding: EdgeInsets.zero, title: Text('${numeroPregunta(p)} · ${p['texto']}'),
          subtitle: Text('${valorDe('${p['numero']}') ?? 'Sin responder'}'),
          onTap: () => irAPaso(pasos.indexWhere((x) => x.tipo == 'pregunta' && x.pregunta?['numero'] == p['numero']))),
      const SizedBox(height: 12),
      TextField(controller: justificaciones['$bloque'], readOnly: finalizada, minLines: 2, maxLines: 4,
        maxLength: 1200, onChanged: (_) => marcarCambio(),
        decoration: InputDecoration(labelText: 'Observaciones del bloque (opcional)', border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)))),
    ]);
  }

  Widget calificacionActual(int bloque) {
    if (esV3) return calificacionV3(bloque);
    final elegida = puntajes['$bloque'];
    final delBloque = preguntas.where((p) => p['bloque'] == bloque).toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('CALIFICACIÓN DEL BLOQUE ${numeroVisibleBloque(bloque)}',
            style: TextStyle(color: Global.primary, fontWeight: FontWeight.w700, fontSize: 12)),
        const SizedBox(height: 12),
        Text('¿Qué nivel describe mejor al establecimiento?',
            style: TextStyle(color: Global.text, fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 10),
        cajaInfo('Revisa las respuestas del bloque. Selecciona una valoracion global '
            'segun la escala de Sentido Verde. El sistema no asigna automaticamente '
            'puntos por respuesta; el indicador AD-07 si se calcula automaticamente.'),
        const SizedBox(height: 18),
        Text('Respuestas que sustentan la valoracion',
            style: TextStyle(color: Global.text, fontSize: 16, fontWeight: FontWeight.w600)),
        const SizedBox(height: 10),
        for (final p in delBloque) ...[
          Builder(builder: (context) {
            final k = '${p['numero']}';
            final valor = valorDe(k);
            final respuesta = p['tipo'] == 'informativa'
                ? 'Verificacion por activo (no se responde aqui)'
                : valor is List
                    ? (valor.isEmpty ? 'Sin responder' : valor.join(', '))
                    : (valor is String && valor.trim().isNotEmpty)
                        ? valor
                        : 'Sin responder';
            final observacion = comentarios[k]?.text.trim() ?? '';
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(13),
                decoration: tarjeta(),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Pregunta $k · ${p['texto']}',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Text(respuesta, style: TextStyle(color: Global.textSecondary)),
                    if (observacion.isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Text('Observacion: $observacion',
                          style: TextStyle(fontSize: 12, color: Global.textSecondary)),
                    ],
                  ],
                ),
              ),
            );
          }),
        ],
        const SizedBox(height: 8),
        Text('Escala de madurez ambiental (0 a 5)',
            style: TextStyle(color: Global.text, fontWeight: FontWeight.w600)),
        const SizedBox(height: 12),
        for (var i = 0; i <= 5; i++) ...[
          opcion(
            letra: '$i',
            texto: descripcionesPuntaje[i],
            seleccionada: elegida == i,
            multiple: false,
            alPulsar: finalizada
                ? null
                : () {
                    setState(() => puntajes['$bloque'] = i);
                    marcarCambio();
                  },
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 8, 12),
            child: Text(detallesPuntaje[i],
                style: TextStyle(color: Global.textSecondary, fontSize: 12)),
          ),
        ],
        const SizedBox(height: 12),
        TextField(
          controller: justificaciones['$bloque'],
          readOnly: finalizada,
          minLines: 2,
          maxLines: 4,
          maxLength: 1200,
          onChanged: (_) => marcarCambio(),
          decoration: InputDecoration(
            labelText: 'Justificacion o evidencia de la calificacion (opcional)',
            hintText: 'Por que seleccionaste este nivel, segun las respuestas y evidencias',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (ad07 != null)
          cajaInfo('Indice AD-07 provisional: ${ad07!.toStringAsFixed(2)} / 5. '
              'Promedio de los cuatro bloques calificados.'),
      ],
    );
  }

  // El bloque 2 se gestiona aqui como inventario, no como pregunta del cuestionario.
  Widget inventarioActual() {
    final inventario = finalizada
        ? (evaluacion?['inventario_snapshot'] as List<dynamic>? ?? [])
        : activos;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('INVENTARIO VERDE HORECA',
            style: TextStyle(color: Global.primary, fontWeight: FontWeight.w700, fontSize: 12)),
        const SizedBox(height: 12),
        Text(finalizada ? 'Inventario al cierre de esta evaluacion' : 'Activos del establecimiento',
            style: TextStyle(color: Global.text, fontSize: 22, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        cajaInfo('El inventario de la Guia HORECA se gestiona por separado. '
            'No tiene preguntas ni puntua en AD-07. Los equipos se registran '
            'en Activos; la caracterizacion tecnica de las categorias MVP '
            'se puede completar mas abajo.', icono: Icons.inventory_2_outlined),
        const SizedBox(height: 18),
        if (inventario.isEmpty)
          const ListTile(title: Text('No hay activos registrados'))
        else
          for (final item in inventario)
            Card(
              child: ListTile(
                leading: const Icon(Icons.kitchen_outlined),
                title: Text('${(item as Map)['nombre'] ?? 'Activo'}'),
                subtitle: Text('Cantidad: ${item['cantidad'] ?? 1} · ${item['tipo'] ?? ''}'),
              ),
            ),
        if (!finalizada && idMipyme != null) ...[
          const SizedBox(height: 18),
          InventarioVerdePanel(idMipyme: idMipyme!),
        ],
        if (finalizada)
          cajaInfo('Esta es la fotografia del inventario al finalizar la visita. '
              'No cambia aunque se actualicen los equipos posteriormente.',
              icono: Icons.lock_outline),
      ],
    );
  }

  Widget revisionFinal() {
    final pendiente = primerPendiente;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('REVISIÓN FINAL',
            style: TextStyle(color: Global.primary, fontWeight: FontWeight.w700, fontSize: 12)),
        const SizedBox(height: 10),
        Text('Revisa antes de finalizar',
            style: TextStyle(color: Global.text, fontSize: 23, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        cajaInfo(
          pendiente == null
              ? (esV3 ? 'Las preguntas obligatorias están completas.' : 'Las preguntas obligatorias y las cuatro calificaciones están completas.')
              : 'Hay elementos pendientes. Puedes guardar un borrador o tocar cada elemento para completarlo.',
          icono: pendiente == null ? Icons.check_circle_outline : Icons.fact_check_outlined,
        ),
        const SizedBox(height: 18),
        for (final p in preguntas) ...[
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 4),
            leading: Icon(
              p['tipo'] == 'informativa'
                  ? Icons.info_outline
                  : respuestaCompleta(p)
                      ? Icons.check_circle_outline
                      : Icons.radio_button_unchecked,
              color: respuestaCompleta(p) ? Global.primary : Global.textSecondary,
            ),
            title: Text('${esV3 ? 'Criterio' : 'Pregunta'} ${numeroPregunta(p)} · ${p['texto']}', maxLines: 2, overflow: TextOverflow.ellipsis),
            subtitle: Text(p['opcional'] == true ? 'Opcional' : p['tipo'] == 'informativa' ? 'Verificación posterior' : respuestaCompleta(p) ? 'Respondida' : 'Pendiente'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => irAPaso(pasos.indexWhere((x) => x.tipo == 'pregunta' && x.pregunta?['numero'] == p['numero'])),
          ),
          const Divider(height: 1),
        ],
        for (final bloque in [1, 3, 4, 5])
          ListTile(
            dense: true,
            leading: Icon(calificaciones.containsKey('$bloque') ? Icons.check_circle_outline : Icons.radio_button_unchecked,
                color: calificaciones.containsKey('$bloque') ? Global.primary : Global.textSecondary),
            title: Text('Calificación del bloque ${numeroVisibleBloque(bloque)}'),
            subtitle: Text(calificaciones.containsKey('$bloque') ? notaTexto(calificaciones['$bloque']) : 'Pendiente'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => irAPaso(pasos.indexWhere((x) => x.tipo == 'puntaje' && x.bloque == bloque)),
          ),
        const SizedBox(height: 18),
        TextField(
          controller: comentarioGeneral,
          readOnly: finalizada,
          maxLines: 3,
          maxLength: 5000,
          onChanged: (_) => marcarCambio(),
          decoration: InputDecoration(
            labelText: 'Observaciones generales (opcional)',
            border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
          ),
        ),
        if (finalizada)
          cajaInfo('Esta evaluación está finalizada y protegida contra modificaciones.',
              icono: Icons.lock_outline),
      ],
    );
  }

  Widget barraBloques(int bloqueActual) {
    return SizedBox(
      height: 42,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 5,
        separatorBuilder: (_, __) => const SizedBox(width: 6),
        itemBuilder: (context, index) {
          final numero = const [1, 3, 4, 5, 6][index];
          final activo = numero == bloqueActual;
          final esquema = Theme.of(context).colorScheme;
          return TextButton(
            onPressed: () => irABloque(numero),
            style: TextButton.styleFrom(
              foregroundColor: activo ? esquema.primary : esquema.onSurfaceVariant,
              backgroundColor: activo
                  ? esquema.primary.withOpacity(0.07)
                  : Colors.transparent,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            child: Text(
              '${numeroVisibleBloque(numero)}. ${nombresActuales[numero]}',
              style: TextStyle(fontSize: 12, fontWeight: activo ? FontWeight.w600 : FontWeight.w400),
            ),
          );
        },
      ),
    );
  }

  Future<void> refrescarHistorial() async {
    if (idMipyme == null) return;
    try {
      final h = await AmbientalApi.listar(idMipyme!);
      final nuevosRegistros = (h['evaluaciones'] as List<dynamic>? ?? [])
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();
      final ultimoPerfil = await leerUltimoPerfil(nuevosRegistros);
      if (!mounted) return;
      setState(() {
        historial = nuevosRegistros;
        perfilGuardado = ultimoPerfil;
        errorPerfil = null;
      });
    } catch (e) {
      avisar(e);
    }
  }

  Widget perfilAmbientalVista() {
    final tema = Theme.of(context);
    final nombreEmpresa =
        '${cliente.Client['mipyme']?['nombre_mipyme'] ?? ''}'.trim();

    if (perfilGuardado == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            errorPerfil ?? 'Esta empresa no tiene evaluaciones guardadas. '
                'Guarda o finaliza el cuestionario para consultar su perfil.',
            textAlign: TextAlign.center,
            style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
          ),
        ),
      );
    }

    final perfilV3 = perfilGuardado!['version_formulario'] == 'HORECA-V3';
    final nombresPerfil = perfilV3 ? nombresBloquesV3 : nombresBloques;
    final puntajesPerfil = <String, num?>{};
    final almacenados = perfilGuardado!['puntajes'];
    if (almacenados is Map) {
      for (final bloque in [1, 3, 4, 5]) {
        final raw = almacenados['$bloque'];
        if (raw is num && raw >= 0 && raw <= 5) puntajesPerfil['$bloque'] = raw;
        else if (perfilV3 && almacenados.containsKey('$bloque') && raw == null) puntajesPerfil['$bloque'] = null;
      }
    }
    final valores = [for (final bloque in [1, 3, 4, 5]) puntajesPerfil['$bloque']];
    final completo = valores.every((valor) => valor != null);
    final double? indicePerfil = double.tryParse('${perfilGuardado!['indice_ad07'] ?? ''}');
    final estaFinalizada = perfilGuardado!['estado'] == 'finalizada';
    final sinAplicables = perfilV3 && puntajesPerfil.length == 4 && valores.every((v) => v == null);
    final fecha = fechaCorta(perfilGuardado!['fecha_visita'] ??
        perfilGuardado!['fecha_evaluacion'] ?? '');

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 860),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Perfil ambiental',
                style: TextStyle(
                  fontSize: 23,
                  fontWeight: FontWeight.w600,
                  color: tema.colorScheme.onSurface,
                ),
              ),
              if (nombreEmpresa.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  nombreEmpresa,
                  style: TextStyle(color: tema.colorScheme.onSurfaceVariant),
                ),
              ],
              const SizedBox(height: 7),
              Text(
                '${estaFinalizada ? 'Última evaluación finalizada' : 'Último borrador guardado'}'
                '${fecha.isEmpty ? '' : ' · $fecha'} · ${etiquetaVersion(perfilGuardado!['version_formulario'])}',
                style: TextStyle(fontSize: 12, color: tema.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 22),
              Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    indicePerfil == null ? (sinAplicables ? 'No aplica' : 'Pendiente') : indicePerfil.toStringAsFixed(2),
                    style: TextStyle(
                      fontSize: 38,
                      height: 1,
                      fontWeight: FontWeight.w600,
                      color: tema.colorScheme.onSurface,
                    ),
                  ),
                  if (indicePerfil != null)
                    Padding(
                      padding: const EdgeInsets.only(left: 6, bottom: 3),
                      child: Text(
                        '/ 5',
                        style: TextStyle(
                          fontSize: 16,
                          color: tema.colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Índice de madurez ambiental · AD-07',
                style: TextStyle(fontSize: 13, color: tema.colorScheme.onSurfaceVariant),
              ),
              const SizedBox(height: 26),
              Divider(color: tema.colorScheme.outline.withOpacity(0.25), height: 1),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, espacio) {
                  final detalle = Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final bloque in [1, 3, 4, 5]) ...[
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 13),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  nombresPerfil[bloque]!,
                                  style: TextStyle(
                                    color: tema.colorScheme.onSurface,
                                    fontSize: 14,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Text(
                                puntajesPerfil.containsKey('$bloque') ? notaTexto(puntajesPerfil['$bloque']) : 'Pendiente',
                                style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: perfilV3 && puntajesPerfil['$bloque'] != null ? colorNota(puntajesPerfil['$bloque']!) : tema.colorScheme.onSurface,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if ((perfilGuardado!['justificaciones_bloques'] is Map) &&
                            ('${(perfilGuardado!['justificaciones_bloques'] as Map)['$bloque'] ?? ''}'.trim().isNotEmpty))
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Align(
                              alignment: Alignment.centerLeft,
                              child: Text(
                                'Justificacion: ${(perfilGuardado!['justificaciones_bloques'] as Map)['$bloque']}',
                                style: TextStyle(fontSize: 12, color: tema.colorScheme.onSurfaceVariant),
                              ),
                            ),
                          ),
                        Divider(height: 1, color: tema.colorScheme.outline.withOpacity(0.15)),
                      ],
                    ],
                  );
                  final grafico = SizedBox(
                    width: 265,
                    height: 265,
                    child: completo
                        ? CustomPaint(
                            painter: _RadarAmbientalPainter(
                              valores.map((v) => v!.toDouble()).toList(),
                              color: tema.colorScheme.primary,
                              linea: tema.colorScheme.outline.withOpacity(0.28),
                            ),
                          )
                        : Center(
                            child: Padding(
                              padding: const EdgeInsets.all(20),
                              child: Text(
                                perfilV3 && puntajesPerfil.length == 4 ? 'El gráfico requiere cuatro bloques aplicables. Los resultados se muestran por separado.' : 'Completa los bloques para ver el gráfico.',
                                style: TextStyle(
                                  color: tema.colorScheme.onSurfaceVariant,
                                  fontSize: 13,
                                ),
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ),
                  );
                  if (espacio.maxWidth < 650) {
                    return Column(
                      children: [
                        SizedBox(width: double.infinity, child: detalle),
                        const SizedBox(height: 18),
                        grafico,
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: detalle),
                      const SizedBox(width: 34),
                      grafico,
                    ],
                  );
                },
              ),
              const SizedBox(height: 10),
              Text(
                estaFinalizada
                    ? 'Resultado guardado de la última evaluación finalizada.'
                    : 'Borrador guardado. El resultado se confirmará al finalizar.',
                style: TextStyle(
                  color: tema.colorScheme.onSurfaceVariant,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget historialVista() {
    return ListView(
      padding: const EdgeInsets.all(18),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 880),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Historial de evaluaciones',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: Global.text)),
                const SizedBox(height: 7),
                Text('Cada evaluación finalizada conserva sus respuestas y resultados originales.',
                    style: TextStyle(color: Global.textSecondary)),
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  onPressed: refrescarHistorial,
                  icon: const Icon(Icons.refresh),
                  label: const Text('Actualizar historial'),
                ),
                const SizedBox(height: 16),
                if (historial.isEmpty)
                  cajaInfo('Todavía no hay evaluaciones guardadas para este cliente.')
                else
                  for (final e in historial)
                    Card(
                      margin: const EdgeInsets.only(bottom: 12),
                      child: Padding(
                        padding: const EdgeInsets.all(8),
                        child: ListTile(
                          leading: CircleAvatar(
                            backgroundColor: Global.primary.withOpacity(0.12),
                            child: Icon(e['estado'] == 'finalizada' ? Icons.lock_outline : Icons.edit_note,
                                color: Global.primary),
                          ),
                          title: Text('Evaluación #${e['id_evaluacion']}'),
                          subtitle: Text(
                            '${fechaCorta(e['fecha_evaluacion'])} · '
                            '${e['estado'] == 'finalizada' ? 'Finalizada' : 'Borrador'} · '
                            '${etiquetaVersion(e['version_formulario'])} · AD-07: ${e['indice_ad07'] ?? (e['estado'] == 'finalizada' && e['version_formulario'] == 'HORECA-V3' ? 'No aplica' : 'Pendiente')}',
                          ),
                          trailing: const Icon(Icons.arrow_forward_ios, size: 16),
                          onTap: () {
                            final id = int.tryParse('${e['id_evaluacion']}');
                            if (id != null) abrirEvaluacion(id);
                          },
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget pieNavegacion(bool esUltimo) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface,
        border: Border(top: BorderSide(color: Global.text.withOpacity(0.12))),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final atras = OutlinedButton.icon(
            onPressed: pasoActual == 0 ? null : () => irAPaso(pasoActual - 1),
            icon: const Icon(Icons.chevron_left),
            label: const Text('Anterior'),
          );
          final adelante = FilledButton.icon(
            onPressed: esUltimo
                ? (finalizada
                    ? () => seleccionarVista('historial')
                    : guardando ? null : () => guardar(true))
                : () => irAPaso(pasoActual + 1),
            icon: Icon(esUltimo
                ? (finalizada ? Icons.history : Icons.check_circle_outline)
                : Icons.chevron_right),
            label: Text(esUltimo
                ? (finalizada ? 'Ver historial' : 'Finalizar evaluación')
                : 'Siguiente'),
          );
          final borrador = OutlinedButton.icon(
            onPressed: finalizada || guardando ? null : () => guardar(false),
            icon: const Icon(Icons.save_outlined),
            label: const Text('Guardar borrador'),
          );
          if (constraints.maxWidth < 600) {
            return Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (!esUltimo)
                  Row(children: [
                    Expanded(child: atras),
                    const SizedBox(width: 10),
                    Expanded(child: adelante),
                  ]),
                if (esUltimo) ...[
                  SizedBox(width: double.infinity, child: adelante),
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: atras),
                ],
                if (!finalizada) ...[
                  const SizedBox(height: 8),
                  SizedBox(width: double.infinity, child: borrador),
                ],
              ],
            );
          }
          return Row(
            children: [
              atras,
              const SizedBox(width: 12),
              if (!finalizada) borrador,
              const Spacer(),
              adelante,
            ],
          );
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (cargando) {
      return const Center(child: CircularProgressIndicator());
    }
    if (formulario == null) {
      return Center(
        child: TextButton.icon(
          onPressed: cargar,
          icon: const Icon(Icons.refresh),
          label: const Text('Reintentar carga del cuestionario'),
        ),
      );
    }

    final lista = pasos;
    final indice = pasoActual >= lista.length ? lista.length - 1 : pasoActual;
    final actual = lista[indice];
    final ultimo = indice == lista.length - 1;
    final tema = Theme.of(context);
    final vista = viendoHistorial
        ? 'historial'
        : viendoPerfil
            ? 'perfil'
            : viendoInventario
                ? 'inventario'
                : 'cuestionario';

    Widget pestana(String id, String titulo) {
      final seleccionada = vista == id;
      return TextButton(
        onPressed: () => seleccionarVista(id),
        style: TextButton.styleFrom(
          foregroundColor: seleccionada
              ? tema.colorScheme.primary
              : tema.colorScheme.onSurfaceVariant,
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        ),
        child: Text(
          titulo,
          style: TextStyle(
            fontWeight: seleccionada ? FontWeight.w600 : FontWeight.w400,
            decoration: seleccionada ? TextDecoration.underline : TextDecoration.none,
            decorationColor: tema.colorScheme.primary,
          ),
        ),
      );
    }

    final esMovil = MediaQuery.sizeOf(context).width < 600;
    final encabezado = Padding(
          padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1000),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 12,
                    runSpacing: 6,
                    children: [
                      Text(
                        'Diagnóstico ambiental',
                        style: TextStyle(
                          fontSize: 21,
                          fontWeight: FontWeight.w600,
                          color: tema.colorScheme.onSurface,
                        ),
                      ),
                      if (finalizada)
                        Text('Finalizada', style: TextStyle(fontSize: 12, color: tema.colorScheme.onSurfaceVariant)),
                      if (cambios)
                        Text('Cambios sin guardar', style: TextStyle(fontSize: 12, color: tema.colorScheme.onSurfaceVariant)),
                    ],
                  ),
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 45,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        pestana('cuestionario', 'Cuestionario'),
                        pestana('inventario', 'Inventario de activos'),
                        pestana('perfil', 'Perfil ambiental'),
                        pestana('historial', 'Historial'),
                        TextButton.icon(
                          onPressed: guardando ? null : nuevaEvaluacion,
                          icon: const Icon(Icons.add, size: 18),
                          label: const Text('Nueva evaluación'),
                        ),
                      ],
                    ),
                  ),
                  if (vista == 'cuestionario') ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            actual.tipo == 'resumen'
                                ? 'Revisión y cierre'
                                : 'Bloque ${numeroVisibleBloque(actual.bloque)} · ${nombresActuales[actual.bloque]}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: tema.colorScheme.onSurface,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          'Paso ${indice + 1} de ${lista.length}',
                          style: TextStyle(color: tema.colorScheme.onSurfaceVariant, fontSize: 12),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    LinearProgressIndicator(
                      value: (indice + 1) / lista.length,
                      minHeight: 4,
                      backgroundColor: tema.colorScheme.primary.withOpacity(0.10),
                      color: tema.colorScheme.primary,
                    ),
                    const SizedBox(height: 9),
                    Text(
                      '$respondidasObligatorias de $totalObligatorias preguntas obligatorias respondidas',
                      style: TextStyle(color: tema.colorScheme.onSurfaceVariant, fontSize: 12),
                    ),
                    const SizedBox(height: 7),
                    barraBloques(actual.bloque),
                  ],
                ],
              ),
            ),
          ),
        );

    return Column(
      children: [
        if (!esMovil || vista != 'cuestionario') encabezado,
        Expanded(
          child: viendoHistorial
              ? historialVista()
              : viendoPerfil
                  ? perfilAmbientalVista()
                  : viendoInventario
                      ? SingleChildScrollView(
                          padding: const EdgeInsets.all(18),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 820),
                              child: inventarioActual(),
                            ),
                          ),
                        )
                  : SingleChildScrollView(
                      controller: desplazamiento,
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (esMovil) encabezado,
                          Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 820),
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 4),
                                child: actual.tipo == 'pregunta'
                                    ? preguntaActual(actual.pregunta!)
                                    : actual.tipo == 'puntaje'
                                        ? calificacionActual(actual.bloque)
                                        : actual.tipo == 'inventario'
                                            ? inventarioActual()
                                            : revisionFinal(),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
        ),
        if (vista == 'cuestionario') pieNavegacion(ultimo),
      ],
    );
  }
}

// Radar de los cuatro bloques que componen AD-07.
// No representa valores ausentes como cero: solo se dibuja con cuatro notas.
class _RadarAmbientalPainter extends CustomPainter {
  final List<double> valores;
  final Color color;
  final Color linea;

  const _RadarAmbientalPainter(this.valores, {required this.color, required this.linea});

  @override
  void paint(Canvas canvas, Size size) {
    final centro = Offset(size.width / 2, size.height / 2);
    final radio = math.min(size.width, size.height) * 0.37;

    Offset punto(int eje, double fraccion) {
      final angulo = -math.pi / 2 + eje * math.pi / 2;
      return Offset(
        centro.dx + radio * fraccion * math.cos(angulo),
        centro.dy + radio * fraccion * math.sin(angulo),
      );
    }

    final guias = Paint()
      ..color = linea
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;

    for (final nivel in [0.25, 0.5, 0.75, 1.0]) {
      final figura = Path()..moveTo(punto(0, nivel).dx, punto(0, nivel).dy);
      for (var i = 1; i < 4; i++) {
        final p = punto(i, nivel);
        figura.lineTo(p.dx, p.dy);
      }
      figura.close();
      canvas.drawPath(figura, guias);
    }
    for (var i = 0; i < 4; i++) {
      canvas.drawLine(centro, punto(i, 1), guias);
      final etiqueta = TextPainter(
        text: TextSpan(
          text: 'B${[1, 3, 4, 5][i]}',
          style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final posicion = punto(i, 1.18);
      etiqueta.paint(
        canvas,
        Offset(posicion.dx - etiqueta.width / 2, posicion.dy - etiqueta.height / 2),
      );
    }

    final perfil = Path();
    for (var i = 0; i < 4; i++) {
      final p = punto(i, valores[i].clamp(0, 5) / 5);
      if (i == 0) {
        perfil.moveTo(p.dx, p.dy);
      } else {
        perfil.lineTo(p.dx, p.dy);
      }
    }
    perfil.close();
    canvas.drawPath(perfil, Paint()..color = color.withOpacity(0.14));
    canvas.drawPath(
      perfil,
      Paint()
        ..color = color
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2,
    );
    for (var i = 0; i < 4; i++) {
      canvas.drawCircle(
        punto(i, valores[i].clamp(0, 5) / 5),
        3.5,
        Paint()..color = color,
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RadarAmbientalPainter oldDelegate) =>
      color != oldDelegate.color ||
      linea != oldDelegate.linea ||
      !List.generate(4, (i) => valores[i] == oldDelegate.valores[i]).every((x) => x);
}
