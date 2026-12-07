import 'package:finanzas_verdes/views/shared/catalog_product_photo.dart';
import 'dart:async';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/app/routes/subrutes/asesorRoutes.dart';
import 'package:finanzas_verdes/controllers/ClientController.dart';
import 'package:finanzas_verdes/main.dart';
import 'package:finanzas_verdes/models/api/fveApi.dart';
import 'package:finanzas_verdes/models/api/fveNegociacionApi.dart';
import 'package:finanzas_verdes/views/asesor/client/fve/negociacionIntegralPanel.dart';
import 'package:finanzas_verdes/views/asesor/client/diagnostico/seleccionarAlternativaDiagnostico.dart';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';

class Procesofveasesor extends StatefulWidget {
  const Procesofveasesor({super.key});
  @override
  State<Procesofveasesor> createState() => _ProcesofveasesorState();
}

class _ProcesofveasesorState extends State<Procesofveasesor> {
  final ClientController cliente = Get.find<ClientController>();
  bool cargando = false;
  bool guardando = false;
  bool esV3 = false;
  bool evaluando = false;
  String? errorEvaluacion;
  Timer? _temporizadorEvaluacion;
  int _revisionEvaluacion = 0;
  String? error;
  List<Map<String, dynamic>> lineas = [];
  List<Map<String, dynamic>> disponibles = [];

  static const List<String> pasos = [
    'Diagnóstico', 'Reemplazos', 'Propuesta', 'PDF', 'Decisión',
    'Financiación', 'Viabilidad', 'Cierre',
  ];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) cargar();
    });
  }

  @override
  void dispose() {
    _temporizadorEvaluacion?.cancel();
    _revisionEvaluacion++;
    super.dispose();
  }

  static int? entero(dynamic valor) {
    if (valor is int) return valor;
    if (valor is num && valor.isFinite && valor == valor.roundToDouble()) return valor.toInt();
    return int.tryParse(valor?.toString() ?? '');
  }
  static String texto(dynamic dato, [String falta = '']) {
    final s = dato?.toString().trim() ?? '';
    return s.isEmpty || s.toLowerCase() == 'null' ? falta : s;
  }
  static Map<String, dynamic> mapa(dynamic value) =>
      value is Map ? Map<String, dynamic>.from(value) : <String, dynamic>{};

  int pasoVisible(Map<String, dynamic> proceso) {
    final original = entero(proceso['paso_actual']) ?? 2;
    if (entero(proceso['version_flujo']) == 8) return original.clamp(1, 8).toInt();
    if (original <= 1) return 1;
    if (original <= 3) return 2;
    return (original - 1).clamp(1, 8).toInt();
  }

  Future<void> cargar() async {
    final id = entero(cliente.ProcesoFve['id_proceso']);
    if (id == null || cargando) return;
    _temporizadorEvaluacion?.cancel();
    _revisionEvaluacion++;
    setState(() { cargando = true; error = null; evaluando = false; errorEvaluacion = null; });
    try {
      final p = await obtenerProcesoFveApi(idProceso: id);
      final respuesta = await obtenerSeleccionFveApi(idProceso: id);
      if (!mounted) return;
      cliente.setProcesoFve(p);
      setState(() {
        esV3 = respuesta['es_v3'] == true;
        lineas = (respuesta['lineas'] as List<dynamic>? ?? [])
            .whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
        disponibles = (respuesta['activos_disponibles'] as List<dynamic>? ?? [])
            .whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      });
    } catch (e) {
      if (mounted) setState(() => error = texto(e));
    } finally {
      if (mounted) setState(() => cargando = false);
    }
  }

  Future<void> cambiarProducto(int indice) async {
    final proceso = mapa(cliente.ProcesoFve);
    final idDiagnostico = entero(proceso['id_diagnostico']);
    final idActivo = entero(lineas[indice]['id_activo']);
    if (idDiagnostico == null || idActivo == null) return;
    final actual = lineas[indice];
    final alternativa = await mostrarSelectorAlternativaDiagnostico(
      context: context,
      idDiagnostico: idDiagnostico,
      idActivo: idActivo,
      seleccionActual: actual['id_item'] == null ? null : {'id_item': actual['id_item']},
    );
    if (alternativa == null || !mounted || guardando || cargando || indice >= lineas.length || entero(lineas[indice]['id_activo']) != idActivo) return;
    final idItem = entero(alternativa['id_item']);
    if (idItem == null) return;
    final proveedor = mapa(alternativa['proveedor']);
    setState(() {
      lineas[indice] = {...lineas[indice],
        'id_item': idItem,
        'nombre_producto': alternativa['nombre'],
        'nombre_proveedor': proveedor['nombre'] ?? alternativa['nombre_proveedor'],
        'precio_base': alternativa['precio_base'],
        'disponible': alternativa['disponible'] == true,
        'origen': 'asesor_fve',
        if (esV3) ...{'estado_ambiental': 'pendiente_dato', 'metricas': null, 'ra07': null, 'referencia_evaluacion': null},
      };
    });
    _programarEvaluacion();
  }

  Future<void> agregarActivo() async {
    final usados = lineas.map((x) => entero(x['id_activo'])).toSet();
    final opciones = disponibles.where((x) => !usados.contains(entero(x['id_activo']))).toList();
    if (opciones.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('No quedan activos disponibles de este diagnóstico.'),
      ));
      return;
    }
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => SafeArea(child: ListView(
        shrinkWrap: true,
        children: [
          const ListTile(title: Text('Agregar activo del diagnóstico')),
          for (final a in opciones)
            ListTile(
              title: Text(texto(a['nombre'], 'Activo')),
              subtitle: Text(texto(a['tipo'])),
              trailing: const Icon(Icons.add_circle_outline),
              onTap: () {
                setState(() => lineas.add({
                  'id_activo': a['id_activo'],
                  'activo_nombre': a['nombre'],
                  'id_item': null,
                  'nombre_producto': null,
                  'cantidad': entero(a['cantidad_maxima']),
                  'cantidad_maxima': a['cantidad_maxima'],
                  'cantidad_existente': a['cantidad_existente'],
                  'cantidad_evaluada': a['cantidad_evaluada'],
                  'origen': 'asesor_fve',
                  'disponible': false,
                }));
                Navigator.pop(ctx);
                _programarEvaluacion();
              },
            ),
        ],
      )),
    );
  }

  List<Map<String, dynamic>> payload() => lineas.map((l) => {
    'id_activo': entero(l['id_activo']),
    'id_item': entero(l['id_item']),
    'cantidad': entero(l['cantidad']),
  }).toList();

  bool _cantidadCorrecta(Map<String,dynamic> l) {
    final q = entero(l['cantidad']);
    final max = esV3 ? entero(l['cantidad_maxima']) : 1;
    return q != null && max != null && q >= 1 && q <= max;
  }

  bool _confirmable(Map<String,dynamic> l) =>
      _cantidadCorrecta(l) && entero(l['id_item']) != null && l['disponible'] == true &&
      (!esV3 || l['estado_ambiental'] == 'elegible');

  void _cambiarCantidad(int indice, int cantidad) {
    if (guardando || cargando || indice >= lineas.length) return;
    final l = lineas[indice];
    final max = esV3 ? entero(l['cantidad_maxima']) : 1;
    if (max == null || cantidad < 1 || cantidad > max) return;
    setState(() => lineas[indice] = {...l, 'cantidad':cantidad,
      if (esV3) ...{'estado_ambiental':'pendiente_dato','metricas':null,'ra07':null,'referencia_evaluacion':null}});
    _programarEvaluacion();
  }

  void _programarEvaluacion() {
    if (!esV3 || !mounted) return;
    _temporizadorEvaluacion?.cancel();
    final revision = ++_revisionEvaluacion;
    final id = entero(cliente.ProcesoFve['id_proceso']);
    if (id == null || lineas.isEmpty || lineas.any((l)=>!_cantidadCorrecta(l))) {
      setState(() { evaluando=false; errorEvaluacion=null; });
      return;
    }
    final datos=payload();
    setState(() { evaluando=true; errorEvaluacion=null; });
    _temporizadorEvaluacion=Timer(const Duration(milliseconds: 300), () async {
      try {
        final r=await evaluarSeleccionFveApi(idProceso:id,lineas:datos);
        if(!mounted || revision!=_revisionEvaluacion || entero(cliente.ProcesoFve['id_proceso'])!=id)return;
        final nuevas=(r['lineas'] as List<dynamic>? ?? []).whereType<Map>()
          .map((e)=>Map<String,dynamic>.from(e)).toList();
        setState(() { lineas=nuevas; evaluando=false; });
      } catch(e) {
        if(!mounted || revision!=_revisionEvaluacion)return;
        setState(() { evaluando=false; errorEvaluacion=texto(e); });
      }
    });
  }

  String _estadoAmbiental(Map<String,dynamic> l) {
    if (entero(l['id_item']) == null) return 'Tecnología sin elegir';
    if (l['disponible'] != true) return 'Producto no disponible';
    if (!esV3) return 'Lista para la propuesta';
    switch(l['estado_ambiental']) {
      case 'elegible': return 'Elegible';
      case 'no_elegible': return 'No elegible';
      case 'no_alcanza_umbral': return 'No alcanza el umbral';
      case 'fuera_alcance': return 'Fuera del alcance';
      default: return evaluando ? 'Calculando evaluación' : 'Pendiente de datos';
    }
  }

  Future<void> guardar({required bool confirmar}) async {
    if (guardando || cargando || (confirmar && (evaluando || errorEvaluacion != null))) return;
    final id = entero(cliente.ProcesoFve['id_proceso']);
    if (id == null) return;
    if (lineas.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Debes incluir al menos un activo en la negociación.'),
      ));
      return;
    }
    if (lineas.any((l) => !_cantidadCorrecta(l))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Revisa las cantidades de reemplazo antes de guardar.'),
      ));
      return;
    }
    if (confirmar && lineas.any((l) => !_confirmable(l))) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
        content: Text('Selecciona productos disponibles y con evaluación válida para todos los activos.'),
      ));
      return;
    }
    _temporizadorEvaluacion?.cancel();
    _revisionEvaluacion++;
    setState(() { guardando = true; evaluando = false; });
    try {
      if (confirmar) {
        await confirmarSeleccionFveApi(idProceso: id, lineas: payload());
      } else {
        await guardarSeleccionFveApi(idProceso: id, lineas: payload());
      }
      await cargar();
      if (mounted && error == null) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(
          confirmar ? 'Reemplazos confirmados. Paso 3: propuesta comercial.' : 'Cambios guardados.',
        )));
      }
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(texto(e))),
      );
    } finally {
      if (mounted) setState(() => guardando = false);
    }
  }

  Future<void> continuarSinReemplazos() async {
    if(!esV3 || guardando || cargando)return;
    final id=entero(cliente.ProcesoFve['id_proceso']);if(id==null)return;
    final si=await showDialog<bool>(context:context,builder:(ctx)=>AlertDialog(
      title:const Text('Continuar solo con expansión'),
      content:const Text('No se incluirán reemplazos en esta selección. El siguiente paso permitirá agregar equipos nuevos; el inventario y el diagnóstico no cambiarán.'),
      actions:[TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
        FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Continuar'))]));
    if(si!=true||!mounted)return;
    _temporizadorEvaluacion?.cancel();_revisionEvaluacion++;
    setState((){guardando=true;evaluando=false;});
    try{
      await confirmarSeleccionFveApi(idProceso:id,lineas:[],sinReemplazos:true);
      await cargar();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(texto(e))));}
    finally{if(mounted)setState(()=>guardando=false);}
  }

  // FVE_ORIGEN_NAVEGACION: siempre consultar el diagnostico original.
  Future<void> verDiagnostico(Map<String, dynamic> p) async {
    final id = entero(p['id_proceso']);
    if(id == null) return;
    try {
      final r = await FveNegociacionApi.solicitud(id, 'GET', '/diagnostico');
      final original = mapa(r['diagnostico']);
      if(original.isEmpty) throw Exception('El diagnostico de origen no se encontro.');
      cliente.setDiagnostico(original);
      await controller.setPage(AsesorRoutes.viewDiagnostico);
    } catch(e) {
      if(mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));
    }
  }

  Widget barraPasos(int paso) => LayoutBuilder(builder: (context, limites) {
    final ancho = limites.maxWidth;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SizedBox(
        width: ancho >= 830 ? ancho : 830,
        child: Row(children: List.generate(pasos.length, (i) {
          final n = i + 1;
          final completado = n < paso;
          final actual = n == paso;
          final color = n <= paso ? Global.primary : Global.textSecondary;
          return Expanded(child: Column(mainAxisSize: MainAxisSize.min, children: [
            Row(children: [
              Expanded(child: Divider(thickness: 1,
                color: i == 0 ? Colors.transparent : n <= paso ? Global.primary : Global.textSecondary.withOpacity(.22))),
              Container(
                width: 25, height: 25,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: completado ? Global.primary : actual ? Global.primary.withOpacity(.10) : Colors.transparent,
                  border: Border.all(color: color, width: actual ? 2 : 1),
                ),
                child: completado ? const Icon(Icons.check, size: 14, color: Colors.white)
                    : Text('$n', style: TextStyle(fontSize: 12, color: color)),
              ),
              Expanded(child: Divider(thickness: 1,
                color: i == pasos.length - 1 ? Colors.transparent : n < paso ? Global.primary : Global.textSecondary.withOpacity(.22))),
            ]),
            const SizedBox(height: 4),
            Text(pasos[i], maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 11, color: color,
                fontWeight: actual ? FontWeight.bold : FontWeight.normal)),
          ]));
        })),
      ),
    );
  });

  String precio(dynamic valor) {
    final n = valor is num ? valor : num.tryParse(texto(valor));
    if (n == null) return 'Precio pendiente';
    return NumberFormat.currency(locale: 'es_CO', symbol: r'$', decimalDigits: 0).format(n);
  }

  Widget fila(int indice, bool editable) {
    final l = lineas[indice];
    final idItem = entero(l['id_item']);
    final existe = idItem != null;
    final disponible = existe && l['disponible'] == true;
    final unidades = entero(l['cantidad']) ?? 0;
    final maximo = esV3 ? entero(l['cantidad_maxima']) : 1;
    final listo = _confirmable(l);
    final metricas = mapa(l['metricas']);
    final precioUnitario = num.tryParse('${l['precio_base']}');
    final subtotal = precioUnitario == null || unidades <= 0 ? null : precioUnitario * unidades;
    final oscuro = controller.isDark.value;
    final verde = oscuro ? const Color(0xFF8DDDB1) : const Color(0xFF166341);
    final fondoNuevo = oscuro ? const Color(0xFF173A30) : const Color(0xFFEDF8F0);
    final bordeNuevo = oscuro ? const Color(0xFF3F9672) : const Color(0xFF9BD2AF);
    final fondoActual = oscuro ? const Color(0xFF2A333A) : const Color(0xFFF4F6F8);
    final fondoAviso = oscuro ? const Color(0xFF4A3620) : const Color(0xFFFFF5E4);
    final colorAviso = oscuro ? const Color(0xFFFFDA9C) : const Color(0xFF8B5519);

    Widget panel({required String titulo, required String nombre,
      required bool destino, required Widget detalle}) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: destino ? fondoNuevo : fondoActual,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: destino ? bordeNuevo : Global.textSecondary.withOpacity(.17),
            width: destino ? 1.5 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo, style: TextStyle(
            color: destino ? verde : Global.textSecondary,
            fontSize: 11, fontWeight: FontWeight.w800, letterSpacing: .7)),
          const SizedBox(height: 12),
          Text(nombre, style: TextStyle(color: destino ? (oscuro ? Colors.white : const Color(0xFF143B29)) : Global.text,
            fontSize: 16, fontWeight: FontWeight.w700, height: 1.25)),
          const SizedBox(height: 10),
          detalle,
        ]),
      );
    }

    final origen = panel(
      titulo: 'EQUIPO ACTUAL DEL DIAGNÓSTICO',
      nombre: texto(l['activo_nombre'], 'Activo sin nombre'),
      destino: false,
      detalle: esV3 ? Text('Unidades existentes: ${entero(l['cantidad_existente']) ?? 'Pendiente'}', style:TextStyle(fontSize:12,color:Global.textSecondary)) : const SizedBox.shrink(),
    );
    final destino = panel(
      titulo: esV3 && !listo ? 'TECNOLOGÍA PROPUESTA' : 'TECNOLOGÍA VERDE',
      nombre: existe ? texto(l['nombre_producto'], 'Producto #$idItem') : 'Aún no se eligió un producto',
      destino: true,
      detalle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (existe) ...[
          CatalogProductPhoto(idItem: idItem, nombre: texto(l['nombre_producto'], 'Producto'), height: 140),
          const SizedBox(height: 9),
          Text('Proveedor: ${texto(l['nombre_proveedor'], 'No identificado')}',
            style: TextStyle(fontSize: 12, color: Global.text)),
          const SizedBox(height: 3),
          Text('Precio unitario del catálogo: ${precio(l['precio_base'])}',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: verde)),
          if (!disponible) ...[
            const SizedBox(height: 10),
            Text('No disponible: elige otra alternativa.',
              style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: colorAviso)),
          ],
        ] else Text('Selecciona una alternativa del catálogo para este reemplazo.',
          style: TextStyle(fontSize: 12, color: Global.textSecondary)),
      ]),
    );

    return Padding(
      padding: const EdgeInsets.only(top: 14),
      child: Container(
        decoration: BoxDecoration(
          color: Global.container,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Global.textSecondary.withOpacity(.22)),
        ),
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Wrap(spacing: 12, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('REEMPLAZO PROPUESTO ${indice + 1} DE ${lineas.length}',
              style: TextStyle(color: Global.text, fontSize: 13,
                fontWeight: FontWeight.w800, letterSpacing: .3)),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(color: listo ? fondoNuevo : fondoAviso, borderRadius: BorderRadius.circular(20),
                border: Border.all(color: listo ? bordeNuevo : colorAviso.withOpacity(.4))),
              child: Text(_estadoAmbiental(l),
                style: TextStyle(color: listo ? verde : colorAviso,
                  fontSize: 11, fontWeight: FontWeight.w700)),
            ),
          ]),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, limites) {
            if (limites.maxWidth < 650) {
              return Column(children: [
                origen,
                Padding(padding: const EdgeInsets.symmetric(vertical: 8),
                  child: Icon(Icons.arrow_downward_rounded, size: 23, color: verde)),
                destino,
              ]);
            }
            return Row(crossAxisAlignment: CrossAxisAlignment.center, children: [
              Expanded(child: origen),
              Padding(padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Icon(Icons.arrow_forward_rounded, size: 27, color: verde)),
              Expanded(child: destino),
            ]);
          }),
          const SizedBox(height: 12),
          Wrap(spacing: 16, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
            Text('Cantidad a reemplazar', style:TextStyle(color:Global.text,fontWeight:FontWeight.w600)),
            if (editable) IconButton(
              tooltip:'Reducir cantidad',
              onPressed: guardando || cargando || unidades <= 1 ? null : () => _cambiarCantidad(indice,unidades-1),
              icon:const Icon(Icons.remove_circle_outline)),
            Text('$unidades',style:TextStyle(color:Global.text,fontSize:18,fontWeight:FontWeight.w800)),
            if (editable) IconButton(
              tooltip:'Aumentar cantidad',
              onPressed:guardando || cargando || maximo==null || unidades>=maximo ? null : () => _cambiarCantidad(indice,unidades+1),
              icon:const Icon(Icons.add_circle_outline)),
            if(esV3) Text('Máximo: ${maximo ?? 'Pendiente'}',style:TextStyle(color:Global.textSecondary,fontSize:12)),
            Text('Inversión: ${precio(subtotal)}',style:TextStyle(color:verde,fontWeight:FontWeight.w700)),
          ]),
          if (!_cantidadCorrecta(l)) ...[
            Text('Cantidad pendiente o superior a la disponible.',style:TextStyle(color:colorAviso,fontSize:12)),
            if(editable && maximo!=null) TextButton(
              onPressed:guardando?null:()=>_cambiarCantidad(indice,maximo),child:Text('Usar $maximo unidades')),
          ],
          if (esV3 && metricas.isNotEmpty && l['estado_ambiental']=='elegible') ...[
            const SizedBox(height:8),
            Wrap(spacing:14,runSpacing:6,children:[
              if (metricas['reduccion_energia'] is num && (metricas['reduccion_energia'] as num)>0)
                Text('Energía: ${NumberFormat('#,##0.##','es_CO').format(metricas['reduccion_energia'])} kWh/mes',style:TextStyle(color:Global.text,fontSize:12)),
              if (metricas['reduccion_agua'] is num && (metricas['reduccion_agua'] as num)>0)
                Text('Agua: ${NumberFormat('#,##0.##','es_CO').format(metricas['reduccion_agua'])} m³/mes',style:TextStyle(color:Global.text,fontSize:12)),
              Text('Ahorro mensual: ${metricas['ahorro_economico_mensual']==null?'No disponible':precio(metricas['ahorro_economico_mensual'])}',style:TextStyle(color:verde,fontSize:12,fontWeight:FontWeight.w600)),
            ]),
          ],
          if (editable) ...[
            const SizedBox(height: 10),
            Wrap(spacing: 8, runSpacing: 4, children: [
              FilledButton.tonalIcon(
                onPressed: guardando ? null : () => cambiarProducto(indice),
                icon: const Icon(Icons.swap_horiz, size: 18),
                label: Text(existe ? 'Cambiar tecnología' : 'Seleccionar tecnología'),
              ),
              if (lineas.length > 1)
                TextButton.icon(
                  onPressed: guardando ? null : () {setState(() => lineas.removeAt(indice));_programarEvaluacion();},
                  icon: const Icon(Icons.remove_circle_outline, size: 17),
                  label: const Text('Quitar de la negociación'),
                ),
            ]),
          ],
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Obx(() => ColoredBox(
    color: Global.bg,
    child: _buildVista(context),
  ));

  Widget _buildVista(BuildContext context) {
    final p = mapa(cliente.ProcesoFve);
    final paso = pasoVisible(p);
    final empresa = texto(p['nombre_mipyme'], texto(mapa(cliente.Client['mipyme'])['nombre_mipyme'], 'Cliente'));
    final esConfirmacion = paso == 2;
    if(paso >= 3) {
      return NegociacionIntegralPanel(
        proceso:p,
        onRefresh:cargar,
        onBack:() async {await controller.backPage();},
        onDiagnostico:() => verDiagnostico(p),
      );
    }
    return Column(children: [
      Container(
        color: Global.container,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        child: Row(children: [
          IconButton(onPressed: controller.backPage, tooltip: 'Volver', icon: const Icon(Icons.arrow_back)),
          const SizedBox(width: 4),
          Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Negociación verde', style: TextStyle(color: Global.text, fontSize: 17, fontWeight: FontWeight.bold)),
            Text(empresa, maxLines: 1, overflow: TextOverflow.ellipsis,
              style: TextStyle(color: Global.textSecondary, fontSize: 12)),
          ])),
          if (cargando || guardando)
            const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
          else IconButton(onPressed: cargar, tooltip: 'Actualizar', icon: const Icon(Icons.refresh)),
        ]),
      ),
      Expanded(child: ListView(padding: const EdgeInsets.all(16), children: [
        barraPasos(paso),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Global.container, borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Global.textSecondary.withOpacity(.18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Expanded(child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('Paso $paso de 8 · ${pasos[paso-1]}',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Global.text)),
                Text('Diagnóstico: ${texto(p['titulo_diagnostico'], 'Registrado')}',
                  style: TextStyle(fontSize: 12, color: Global.textSecondary),
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              ])),
              TextButton.icon(onPressed: () => verDiagnostico(p),
                icon: const Icon(Icons.open_in_new, size: 15), label: const Text('Ver diagnóstico')),
            ]),
            const SizedBox(height: 9),
            Divider(color: Global.textSecondary.withOpacity(.16), height: 1),
            const SizedBox(height: 10),
            if (error != null)
              Padding(padding: const EdgeInsets.symmetric(vertical: 10), child: Text(error!,
                style: const TextStyle(color: Colors.red))),
            if (cargando && lineas.isEmpty) const LinearProgressIndicator(),
            if (error == null) ...[
              if (paso == 1)
                const Padding(
                  padding: EdgeInsets.only(bottom: 10),
                  child: Text('Este paso corresponde al diagnóstico que dio origen a la negociación. Puedes consultarlo en Ver diagnóstico.'),
                ),
              Text(paso == 1 ? 'Diagnóstico de origen' : esConfirmacion ? 'Confirma los reemplazos propuestos' : 'Selección confirmada',
                style: TextStyle(color: Global.text, fontWeight: FontWeight.w800, fontSize: 17)),
              if (esConfirmacion) ...[
                const SizedBox(height: 7),
                Text('Cada equipo del diagnóstico se vincula con una tecnología propuesta. Revisa ambos lados del cambio antes de generar la propuesta comercial.',
                  style: TextStyle(color: Global.textSecondary, fontSize: 13, height: 1.3)),
                const SizedBox(height: 12),
                Container(width: double.infinity, padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(color: Global.primary.withOpacity(.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Global.primary.withOpacity(.28))),
                  child: Wrap(spacing: 14, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text('${lineas.length} activo(s) a revisar',
                        style: TextStyle(color: Global.text, fontWeight: FontWeight.w700)),
                      Text('${lineas.where((l) => entero(l['id_item']) != null && l['disponible'] == true).length} alternativa(s) disponibles',
                        style: TextStyle(color: Global.textSecondary)),
                    ])),
                const SizedBox(height: 9),
                Text(esV3 ? 'Selecciona la cantidad a reemplazar, hasta el máximo evaluado y disponible.' : 'Confirma un reemplazo por activo en esta evaluación anterior.',
                  style: TextStyle(color: Global.textSecondary, fontSize: 12)),
              ],
              if (lineas.isEmpty)
                Padding(padding: const EdgeInsets.symmetric(vertical: 12),
                  child: Text(esV3?'Sin reemplazos seleccionados. Puedes añadir activos del diagnóstico o continuar con expansión.':'Este diagnóstico aún no tiene una selección guardada para FVE. Vuelve al diagnóstico, elige los productos y pulsa "Guardar selección para FVE".',
                    style: TextStyle(color: Global.textSecondary))),
              if (evaluando) const LinearProgressIndicator(),
              if (errorEvaluacion!=null) Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[Text(errorEvaluacion!,style:const TextStyle(color:Colors.red)),TextButton(onPressed:_programarEvaluacion,child:const Text('Reintentar evaluación'))]),
              for (int i = 0; i < lineas.length; i++) fila(i, esConfirmacion),
              if (esConfirmacion) ...[
                const SizedBox(height: 14),
                Wrap(spacing: 10, runSpacing: 8, children: [
                  OutlinedButton.icon(onPressed: guardando ? null : agregarActivo,
                    icon: const Icon(Icons.add, size: 17), label: const Text('Añadir otro activo del diagnóstico')),
                  OutlinedButton(onPressed: guardando ? null : () => guardar(confirmar: false),
                    child: const Text('Guardar cambios')),
                  FilledButton.icon(
                    onPressed: guardando || cargando || evaluando || errorEvaluacion!=null || lineas.isEmpty || lineas.any((l) => !_confirmable(l))
                      ? null : () => guardar(confirmar: true),
                    icon: const Icon(Icons.check_circle_outline, size: 18),
                    label: const Text('Confirmar reemplazos y continuar')),
                  if(esV3) OutlinedButton.icon(onPressed:guardando||cargando?null:continuarSinReemplazos,
                    icon:const Icon(Icons.add_box_outlined),label:const Text('Continuar solo con expansión')),
                ]),
              ] else if (paso == 3) ...[
                const SizedBox(height: 10),
                Text('Los activos y productos quedaron confirmados. El siguiente trabajo es generar la propuesta comercial.',
                  style: TextStyle(color: Global.textSecondary, fontSize: 12)),
                const SizedBox(height: 8),
                OutlinedButton(onPressed: guardando ? null : () => guardar(confirmar: false),
                  child: const Text('Editar selección antes de la propuesta')),
              ],
            ],
          ]),
        ),
      ])),
    ]);
  }
}
