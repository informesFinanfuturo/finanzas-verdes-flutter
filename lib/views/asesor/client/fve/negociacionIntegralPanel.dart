import 'package:finanzas_verdes/views/shared/catalog_product_photo.dart';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/models/api/fveApi.dart';
import 'package:finanzas_verdes/models/api/fveNegociacionApi.dart';
import 'package:file_picker/file_picker.dart';
import 'visorPdfFveNativo.dart' if (dart.library.js_interop) 'visorPdfFveWeb.dart';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:intl/intl.dart';
import 'dialogoLineaAdicionalFve.dart';
import 'selectorOpcionesFve.dart';
import 'historialFve.dart';

class NegociacionIntegralPanel extends StatefulWidget {
  final Map<String,dynamic> proceso;
  final Future<void> Function() onRefresh;
  final Future<void> Function() onBack;
  final Future<void> Function() onDiagnostico;
  const NegociacionIntegralPanel({super.key,required this.proceso,
    required this.onRefresh,required this.onBack,required this.onDiagnostico});
  @override State<NegociacionIntegralPanel> createState()=>_NegociacionIntegralPanelState();
}

class _NegociacionIntegralPanelState extends State<NegociacionIntegralPanel> {
  static const etiquetas=['Diagnóstico','Reemplazos','Propuesta','Revisar y emitir','Decisión','Financiación','Viabilidad','Cierre'];
  Map<String,dynamic> info={};
  List<Map<String,dynamic>> seleccion=[];
  Map<String,dynamic> resumenSeleccion={};
  Map<String,dynamic> controlSeleccion={};
  bool seleccionV3=false;
  bool confirmadaV3=false;
  List<Map<String,dynamic>> adicionales=[];
  List<Map<String,dynamic>> adicionalesEvaluados=[];
  Map<String,dynamic> clasificacion={};
  bool evaluandoInversion=false, abriendoCatalogo=false;
  String? errorInversion;
  int _revisionInversion=0;
  bool cargando=true, trabajando=false;
  String? error;
  Uint8List? vistaPreviaBytes;
  int? vistaPreviaId;
  bool cargandoVistaPrevia=false;
  bool _modalPresentacionAbierto=false;
  String? errorVistaPrevia;
  String? decisionElegida;
  String? errorDecision;
  final TextEditingController motivoDecision = TextEditingController();
  String modalidad='recursos_propios',credito='pendiente';
  bool editarSimulacion=false;
  bool propiosConfirmados=false;
  String? _formularioFinanciero;
  static int? _importe(String t) {
    if(!RegExp(r'^\d+$').hasMatch(t))return null;
    final n=int.tryParse(t);return n!=null&&n>=0&&n<=1000000000000?n:null;
  }
  Map<String,dynamic> _registroDePropuesta(String lista,Map<String,dynamic>? propuesta){
    if(propuesta==null)return {};
    for(final r in _lista(info[lista])){
      if('${r['id_propuesta']}'=='${propuesta['id_propuesta']}')return r;
    }
    return {};
  }
  final TextEditingController observacion=TextEditingController();
  final TextEditingController propios=TextEditingController(text:'0');
  final TextEditingController solicitado=TextEditingController(text:'0');
  final TextEditingController aprobado=TextEditingController(text:'0');

  int get idProceso=>_numero(widget.proceso['id_proceso']);
  int get pasoReal=>_numero(widget.proceso['paso_actual']).clamp(1,8).toInt();
  bool get simulacionDisponible=>_numero(_mapa(info['proceso'])['id_proceso'])==idProceso&&_mapa(info['integracion_linix'])['simulacion_habilitada']==true;
  Map<String,dynamic> get simulacion=>simulacionDisponible?_mapa(info['simulacion_linix']):{};
  int get paso=>pasoReal==7&&!editarSimulacion&&simulacion['estado']=='viable_simulado'?8:pasoReal;
  static int _numero(dynamic x)=>x is num?x.toInt():int.tryParse('$x')??0;
  static String _texto(dynamic x,[String alt=''])=>x==null||x.toString().isEmpty?alt:x.toString();
  static Map<String,dynamic> _mapa(dynamic x)=>x is Map?Map<String,dynamic>.from(x):<String,dynamic>{};
  static List<Map<String,dynamic>> _lista(dynamic x)=>x is List?x.whereType<Map>().map((m)=>Map<String,dynamic>.from(m)).toList():[];
  static String pesos(dynamic valor){final n=num.tryParse('$valor')??0;
    return NumberFormat.currency(locale:'es_CO',symbol:r'$',decimalDigits:0).format(n);}
  @override void initState(){super.initState();WidgetsBinding.instance.addPostFrameCallback((_)=>_cargar());}
  @override void didUpdateWidget(covariant NegociacionIntegralPanel old){
    super.didUpdateWidget(old);
    if(old.proceso['id_proceso']!=widget.proceso['id_proceso'])editarSimulacion=false;
    if(old.proceso['id_proceso']!=widget.proceso['id_proceso'] ||
      (old.proceso['paso_actual']!=widget.proceso['paso_actual'] && paso==5)) {
      decisionElegida=null;
      errorDecision=null;
      motivoDecision.clear();
    }
    if(old.proceso['paso_actual']!=widget.proceso['paso_actual']||
       old.proceso['id_proceso']!=widget.proceso['id_proceso']) {
      WidgetsBinding.instance.addPostFrameCallback((_)=>_cargar());
    }
  }
  @override void dispose(){motivoDecision.dispose();observacion.dispose();propios.dispose();solicitado.dispose();aprobado.dispose();super.dispose();}
  Future<void> _cargar() async {
    if(!mounted || idProceso<=0)return;
    final procesoActual=idProceso;
    _revisionInversion++;
    setState((){cargando=true;error=null;evaluandoInversion=false;});
    try{
      final r=await FveNegociacionApi.solicitud(idProceso,'GET','');
      final a=await obtenerSeleccionFveApi(idProceso:idProceso);
      if(!mounted||idProceso!=procesoActual)return;
      final props=_lista(r['propuestas']);
      final detalle=props.isEmpty?<String,dynamic>{}:_mapa(props.first['detalle']);
      setState((){info=r;seleccion=_lista(a['lineas']);resumenSeleccion=_mapa(a['resumen']);controlSeleccion=_mapa(a['control_ra05']);seleccionV3=a['es_v3']==true;confirmadaV3=a['confirmado_v3']==true;
        adicionales=_lista(detalle['lineas_adicionales']);adicionalesEvaluados=[];clasificacion={};errorInversion=null;});
      if(paso==3&&seleccionV3&&confirmadaV3)await _evaluarAdicionales();
      if (paso == 4) {
        final propuestas = _lista(r['propuestas']);
        if (propuestas.isNotEmpty && propuestas.first['estado']=='borrador') {
          final borrar = propuestas.first;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _actualizarVistaPrevia(borrar);
          });
        }
      } else if (vistaPreviaBytes != null || errorVistaPrevia != null) {
        setState(() { vistaPreviaBytes=null; vistaPreviaId=null; errorVistaPrevia=null; });
      }
      final actual=presentada;
      final clave='$idProceso:$paso:${actual?['id_propuesta']}';
      if(paso==6&&actual!=null&&_formularioFinanciero!=clave){
        final f=_registroDePropuesta('financiaciones',actual);
        modalidad=_texto(f['modalidad'],'recursos_propios');
        propios.text=_texto(f['recursos_propios'],'${_numero(actual['total_inversion'])}');
        solicitado.text=_texto(f['credito_solicitado'],'0');
        observacion.text=_texto(f['observacion']);
      }
      if(pasoReal==7&&actual!=null){
        final fin=_registroDePropuesta('financiaciones',actual);
        final v=simulacion;
        final usaCredito=_numero(fin['credito_solicitado'])>0;
        credito=usaCredito?_texto(v['escenario'],'pendiente'):'no_aplica';
        if(usaCredito&&!['pendiente','completo','parcial','rechazado'].contains(credito))credito='pendiente';
        propiosConfirmados=v['recursos_propios_confirmados']==true;
        aprobado.text=_texto(v['monto_credito_simulado'],'0');
        observacion.clear();
      }
      if(_formularioFinanciero!=clave&&paso==8)observacion.clear();
      _formularioFinanciero=clave;
    }catch(e){if(mounted)setState(()=>error=e.toString());}
    finally{if(mounted)setState(()=>cargando=false);}
  }
  Future<void> _accion(String ruta,[Map<String,dynamic>? datos]) async{
    if(trabajando)return;
    setState(()=>trabajando=true);
    try{
      await FveNegociacionApi.solicitud(idProceso,'POST',ruta,datos ?? {});
      if(!mounted)return;
      if(datos?['simulacion']==true)setState(()=>editarSimulacion=false);
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(datos?['simulacion']==true?'Escenario DEMO guardado. No es una operación financiera real.':'Operación guardada correctamente.')));
      await widget.onRefresh();
      if(mounted)await _cargar();
    }catch(e){if(mounted){
      if(ruta=='/presentar'&&paso==4)setState((){vistaPreviaBytes=null;errorVistaPrevia=e.toString();});
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));
    }}
    finally{if(mounted)setState(()=>trabajando=false);}
  }
  Future<void> _evaluarAdicionales() async {
    final revision=++_revisionInversion;
    final procesoActual=idProceso;
    setState((){evaluandoInversion=true;errorInversion=null;clasificacion={};adicionalesEvaluados=[];});
    try{
      final r=await FveNegociacionApi.solicitud(procesoActual,'POST','/adicionales/evaluar',{'lineas_adicionales':adicionales});
      if(!mounted||revision!=_revisionInversion||idProceso!=procesoActual||paso!=3)return;
      setState((){adicionalesEvaluados=_lista(r['adicionales_evaluados']);clasificacion=_mapa(r['clasificacion_inversion']);});
    }catch(e){if(mounted&&revision==_revisionInversion)setState(()=>errorInversion=e.toString());}
    finally{if(mounted&&revision==_revisionInversion)setState(()=>evaluandoInversion=false);}
  }
  Map<String,String> _vinculosVerdes(){
    final verdes=<String,String>{};
    for(final l in seleccion){if(l['estado_ambiental']=='elegible'&&_numero(l['id_activo'])>0){
      verdes['R:${l['id_activo']}']=_texto(l['nombre_producto'],_texto(l['activo_nombre'],'Activo'));}}
    for(final l in adicionalesEvaluados){if(l['tipo_linea']=='expansion'&&l['estado_ambiental']=='elegible'){
      verdes['E:${l['id_item']}']=_texto(l['producto_nombre'],'Equipo adicional');}}
    return verdes;
  }
  Future<void> _editarAdicional([int? indice]) async{
    if(trabajando||evaluandoInversion||abriendoCatalogo||!confirmadaV3)return;
    final procesoActual=idProceso;
    setState(()=>abriendoCatalogo=true);
    try{
      final r=await FveNegociacionApi.solicitud(procesoActual,'GET','/catalogo-adicional');
      if(!mounted||idProceso!=procesoActual||paso!=3)return;
      final linea=await showDialog<Map<String,dynamic>>(context:context,builder:(_)=>DialogoLineaAdicionalFve(
        catalogo:_lista(r['productos']),verdes:_vinculosVerdes(),inicial:indice==null?null:adicionales[indice]));
      if(linea==null||!mounted||idProceso!=procesoActual||paso!=3)return;
      setState((){if(indice==null){adicionales.add(linea);}else{adicionales[indice]=linea;}});
      await _evaluarAdicionales();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>abriendoCatalogo=false);}
  }
  String _tipoAdicional(dynamic t)=>switch(t){
    'expansion'=>'Expansión','complementario'=>'Costo complementario','no_verde'=>'Producto no verde',_=>'Producto adicional'};
  String _estadoAdicional(Map<String,dynamic> l){
    if(l['clasificacion_inversion']=='verde')return 'Elegible · Sin ahorro por reemplazo';
    if(l['clasificacion_inversion']=='complementario')return 'Complementario · Componente verde potencial';
    if(l['clasificacion_inversion']=='no_verde')return 'No verde';
    final pendientes=_mapa(l['evaluacion_v3'])['pendientes'];
    final motivo=_texto(l['motivo_pendiente'],pendientes is List?pendientes.join('; '):'Revisa los datos del producto.');
    final estado=_texto(l['estado_ambiental']);
    return '${estado=='no_elegible'||estado=='fuera_alcance'?'No elegible':'Pendiente de evaluación'} · $motivo';
  }
  Widget _detalleAdicional(int i){
    final l=adicionales[i];final f=i<adicionalesEvaluados.length?adicionalesEvaluados[i]:<String,dynamic>{};
    final puedeEditar=!trabajando&&!evaluandoInversion&&!abriendoCatalogo;
    final clas=_texto(f['clasificacion_inversion']);
    final color=clas=='verde'||clas=='complementario'?Global.primary:clas=='no_verde'?Global.textSecondary:Colors.orange;
    return Container(padding:const EdgeInsets.all(12),margin:const EdgeInsets.only(bottom:8),decoration:BoxDecoration(
      color:Global.bg,borderRadius:BorderRadius.circular(12),border:Border.all(color:Global.textSecondary.withOpacity(.14))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[
          CatalogProductPhoto(idItem:l['id_item'],nombre:_texto(f['producto_nombre'],'Producto'),width:72,height:72),
          const SizedBox(width:10),
          Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(_tipoAdicional(l['tipo']),style:TextStyle(color:color,fontWeight:FontWeight.w600,fontSize:12)),
          Text(_texto(f['producto_nombre'],'Producto #${l['id_item']}'),style:TextStyle(color:Global.text,fontWeight:FontWeight.w700,fontSize:15)),
          if(f.isNotEmpty)Text('${_texto(f['proveedor_nombre'])} · ${l['cantidad']} unidad(es) · ${pesos(f['precio_unitario'])} por unidad',style:TextStyle(color:Global.textSecondary,fontSize:12)),
          if(f.isNotEmpty)Text('Subtotal: ${pesos(f['subtotal'])}',style:TextStyle(color:Global.text,fontWeight:FontWeight.w700)),
        ])),IconButton(tooltip:'Editar línea',onPressed:puedeEditar?()=>_editarAdicional(i):null,icon:const Icon(Icons.edit_outlined)),
          IconButton(tooltip:'Quitar línea',onPressed:puedeEditar?(){setState(()=>adicionales.removeAt(i));_evaluarAdicionales();}:null,icon:const Icon(Icons.delete_outline))]),
        if(l['tipo']=='expansion')Text('Espacio: ${l['espacio_instalacion']}',style:TextStyle(color:Global.textSecondary,fontSize:12)),
        if(l['tipo']=='complementario')Text('Vinculado a: ${_vinculosVerdes()[l['vinculo_verde']]??'Activo pendiente'}',style:TextStyle(color:Global.textSecondary,fontSize:12)),
        if(l['tipo']!='expansion')Text(_texto(l['justificacion']),style:TextStyle(color:Global.textSecondary,fontSize:12)),
        if(f.isNotEmpty)Text(_estadoAdicional(f),style:TextStyle(color:color,fontSize:12,fontWeight:FontWeight.w600)),
      ]));
  }
  Widget _resumenClasificacion([Map<String,dynamic>? datosClasificacion]){
    final c=datosClasificacion??clasificacion;
    final total=num.tryParse('${c['total_inversion']}')??0;
    final datos=[['Activos verdes','activos_verdes',Global.primary],['Costos complementarios','costos_complementarios',const Color(0xFF8CAD4F)],
      ['Activos no verdes','activos_no_verdes',Global.textSecondary],['Pendientes','pendientes',Colors.orange]];
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      if(total>0) ClipRRect(borderRadius:BorderRadius.circular(6),child:SizedBox(height:12,child:Row(children:[
        for(final d in datos) if(_numero(c[d[1]])>0) Expanded(flex:(_numero(c[d[1]])/total*10000).round().clamp(1,10000).toInt(),child:ColoredBox(color:d[2] as Color)),
      ]))),
      const SizedBox(height:10),
      for(final d in datos) if(d[1]!='pendientes'||_numero(c[d[1]])>0) Padding(padding:const EdgeInsets.only(bottom:6),child:Row(children:[
        Container(width:9,height:9,decoration:BoxDecoration(color:d[2] as Color,borderRadius:BorderRadius.circular(2))),const SizedBox(width:8),
        Expanded(child:Text(d[0].toString(),style:TextStyle(color:Global.textSecondary,fontSize:13))),Text(pesos(c[d[1]]),style:TextStyle(color:Global.text,fontWeight:FontWeight.w700)),
      ])),
      Divider(color:Global.textSecondary.withOpacity(.18)),
      Row(children:[Expanded(child:Text('Componente verde potencial',style:TextStyle(color:Global.text,fontWeight:FontWeight.w700))),
        Text(pesos(c['componente_verde_potencial']),style:TextStyle(color:Global.primary,fontWeight:FontWeight.w800,fontSize:17))]),
      const SizedBox(height:5),
      Text('Clasificación de la propuesta. La cartera verde se determinará con la factura del proveedor y la financiación efectiva.',style:TextStyle(color:Global.textSecondary,fontSize:12)),
    ]);
  }
  Future<void> _volverSeleccion() async{
    if(trabajando || (seleccion.isEmpty&&!seleccionV3))return;
    setState(()=>trabajando=true);
    try{
      await guardarSeleccionFveApi(idProceso:idProceso,lineas:seleccion.map((l)=>{
        'id_activo':_numero(l['id_activo']),
        'id_item':l['id_item'] == null?null:_numero(l['id_item']),
        'cantidad':_numero(l['cantidad']),
      }).toList(),sinReemplazos:seleccionV3&&seleccion.isEmpty);
      if(!mounted)return;
      await widget.onRefresh();
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>trabajando=false);}
  }
  Widget _validacionEmision(Map<String,dynamic> detalle) {
    final validacion=_mapa(detalle['validacion_emision']);
    final control=_mapa(validacion['ra05']??detalle['control_ra05']);
    final ahorro=_mapa(validacion['ra07']);
    bool pendiente(String r)=>_mapa(control[r])['estado']=='requiere_revision'||(control['requiere_revision']==true&&!['energia','agua'].any((k)=>_mapa(control[k])['estado']=='requiere_revision'));
    final fmt=NumberFormat('#,##0.##','es_CO');
    String porcentaje(dynamic valor){final n=num.tryParse('$valor');return n==null?'': '${fmt.format(n)} %';}
    String importe(dynamic valor){final n=num.tryParse('$valor');return n==null?'No disponible': '\$${fmt.format(n)}';}
    return Container(width:double.infinity,padding:const EdgeInsets.all(14),
      decoration:BoxDecoration(color:Global.primary.withOpacity(.055),borderRadius:BorderRadius.circular(12),border:Border.all(color:Global.primary.withOpacity(.22))),
      child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Row(children:[Icon(Icons.verified_outlined,color:Global.primary,size:20),const SizedBox(width:8),
          Expanded(child:Text('Validación previa completada',style:TextStyle(color:Global.text,fontWeight:FontWeight.w700)))]),
        const SizedBox(height:6),
        Text('Selección, evaluación, precios y disponibilidad comprobados. Se verificarán nuevamente al emitir.',style:TextStyle(color:Global.textSecondary,fontSize:12)),
        for(final r in ['energia','agua']) ...[
          if(_mapa(control[r])['estado']!=null&&_mapa(control[r])['estado']!='no_aplica')
            Padding(padding:const EdgeInsets.only(top:5),child:Text('RA-05 ${r=='energia'?'energía':'agua'}: ${pendiente(r)?'Ahorro estimado pendiente de validación técnica':_mapa(control[r])['estado']=='dentro_limite'?porcentaje(_mapa(control[r])['porcentaje'])+' · Dentro del umbral': 'Pendiente de datos'}',style:TextStyle(color:Global.text,fontSize:12))),
          if(_mapa(ahorro[r])['estado']!=null&&_mapa(ahorro[r])['estado']!='no_aplica')
            Padding(padding:const EdgeInsets.only(top:5),child:Text('RA-07 ${r=='energia'?'energía':'agua'}: ${pendiente(r)?'Ahorro estimado pendiente de validación técnica':_mapa(ahorro[r])['estado']=='calculado'?importe(_mapa(ahorro[r])['ahorro_cop_mes'])+'/mes · '+_texto(_mapa(_mapa(ahorro[r])['tarifa'])['mes_referencia']):'No disponible (datos pendientes)'}',style:TextStyle(color:Global.text,fontSize:12))),
        ],
      ]));
  }
  Future<void> _actualizarVistaPrevia(Map<String,dynamic> propuesta) async {
    if (cargandoVistaPrevia || !mounted || paso!=4) return;
    final id=_numero(propuesta['id_propuesta']);
    final procesoActual=idProceso;
    if (id<=0) return;
    setState(() { cargandoVistaPrevia=true; errorVistaPrevia=null; vistaPreviaBytes=null; vistaPreviaId=id; });
    try {
      final bytes=await FveNegociacionApi.vistaPreviaPdf(idProceso,id);
      if (!mounted || paso!=4 || vistaPreviaId!=id || idProceso!=procesoActual) return;
      setState(() => vistaPreviaBytes=bytes);
    } catch(e) {
      if (mounted && paso==4 && vistaPreviaId==id && idProceso==procesoActual) {
        setState(() => errorVistaPrevia=e.toString());
      }
    } finally {
      if (mounted) setState(() => cargandoVistaPrevia=false);
    }
  }
  Future<void> _confirmarPresentacion() async {
    if (trabajando || cargandoVistaPrevia || vistaPreviaBytes==null || _modalPresentacionAbierto) return;
    // El iframe web captura los clics por encima de los dialogos Flutter.
    // Se desmonta solo durante la confirmacion y se restaura al cerrarla.
    setState(() => _modalPresentacionAbierto=true);
    try {
      // Esperar a que Flutter retire el HtmlElementView del DOM.
      await WidgetsBinding.instance.endOfFrame;
      if (!mounted || paso!=4) return;
      final aceptar=await showDialog<bool>(
        context:context,
        builder:(ctx)=>AlertDialog(
          title:const Text('Emitir propuesta definitiva'),
          content:const Text('Esta versi\u00f3n se registrar\u00e1 como presentada y no podr\u00e1 editarse. Revisa el PDF antes de continuar.'),
          actions:[
            TextButton(onPressed:()=>Navigator.pop(ctx,false),child:const Text('Cancelar')),
            FilledButton(onPressed:()=>Navigator.pop(ctx,true),child:const Text('Presentar propuesta')),
          ],
        ),
      );
      if (aceptar==true && mounted && paso==4) await _accion('/presentar');
    } finally {
      if (mounted) setState(() => _modalPresentacionAbierto=false);
    }
  }
  Future<void> _registrarDecision() async {
    if(trabajando || cargando || !mounted || paso!=5) return;
    final elegida=decisionElegida;
    final procesoRevisado=idProceso;
    final propuestaRevisada=_numero(presentada?['id_propuesta']);
    if(propuestaRevisada<=0)return;
    if(elegida==null || !['interesado','suspendido','desinteresado'].contains(elegida)) return;
    final motivo=motivoDecision.text.trim();
    if(elegida!='interesado' && motivo.isEmpty){
      setState(()=>errorDecision='Registra el motivo que expresó el cliente antes de continuar.');
      return;
    }
    if(motivo.length>1500){
      setState(()=>errorDecision='La observación no puede superar 1.500 caracteres.');
      return;
    }
    setState(()=>errorDecision=null);
    final nombre=elegida=='interesado' ? 'continuar' : elegida=='suspendido' ? 'esperar' : 'no continuar';
    final consecuencia=elegida=='interesado'
      ? 'Se registrará el interés del cliente. El paso 6 corresponde a la planificación financiera, pendiente de reglas de negocio.'
      : elegida=='suspendido'
        ? 'La negociación quedará suspendida y podrá reanudarse.'
        : 'Se registrará el desistimiento de esta propuesta y el proceso pasará al cierre.';
    final confirmado=await showDialog<bool>(
      context:context,
      builder:(ctx)=>AlertDialog(
        title:const Text('Confirmar decisión del cliente'),
        content:Text('El cliente decidió $nombre.\n\n$consecuencia\n\n¿Confirmas que esta fue su respuesta?'),
        actions:[
          TextButton(onPressed:()=>Navigator.of(ctx).pop(false),child:const Text('Volver')),
          FilledButton(onPressed:()=>Navigator.of(ctx).pop(true),child:const Text('Confirmar y registrar')),
        ],
      ),
    );
    if(confirmado!=true || !mounted || paso!=5 || idProceso!=procesoRevisado) return;
    await _accion('/decision',{'id_propuesta':propuestaRevisada,'decision':elegida,'observacion':motivo});
  }

  bool _decisionReanudada(int idPropuesta){
    if(idPropuesta<=0)return false;
    for(final evento in _lista(info['historial'])){
      if(_numero(_mapa(evento['detalle'])['id_propuesta'])!=idPropuesta)continue;
      if(evento['accion']=='NEGOCIACION_REANUDADA')return true;
      if(evento['accion']=='DECISION_CLIENTE')return false;
    }
    return false;
  }

  Future<void> _reanudarDecision() async {
    if(trabajando || !mounted || paso!=5)return;
    final propuestaRevisada=_numero(presentada?['id_propuesta']);
    if(propuestaRevisada<=0)return;
    await _accion('/reanudar',{'id_propuesta':propuestaRevisada});
    if(!mounted)return;
    if(_decisionReanudada(propuestaRevisada)){
      setState((){
        decisionElegida=null;
        errorDecision=null;
        motivoDecision.clear();
      });
    }
  }

  Future<void> _descargar(Map<String,dynamic> prop) async{
    if(trabajando)return;
    setState(()=>trabajando=true);
    try{
      final bytes=await FveNegociacionApi.pdf(idProceso,_numero(prop['id_propuesta']));
      final destino = await FilePicker.saveFile(
        dialogTitle:'Guardar propuesta FVE',
        fileName:'FVE_${idProceso}_V${prop['numero_version']}.pdf',
        mimeType:'application/pdf',
        type:FileType.custom,allowedExtensions:['pdf'],bytes:bytes,
      );
      // Si se cancela la seleccion de destino, no afirmar que se guardo el PDF.
      if(!mounted || destino == null) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content:Text('Propuesta PDF guardada correctamente.')));
    }catch(e){if(mounted)ScaffoldMessenger.of(context).showSnackBar(SnackBar(content:Text(e.toString())));}
    finally{if(mounted)setState(()=>trabajando=false);}
  }
  Widget _boton(String etiqueta,VoidCallback? fn,{bool principal=true}) =>
    principal?FilledButton(onPressed:trabajando?null:fn,child:Text(etiqueta)):
      OutlinedButton(onPressed:trabajando?null:fn,child:Text(etiqueta));
  Widget _campo(TextEditingController c,String titulo,{bool numerico=false})=>
    TextField(controller:c,keyboardType:numerico?TextInputType.number:TextInputType.text,
      decoration:InputDecoration(labelText:titulo,isDense:true,border:const OutlineInputBorder()));
  Widget _campoImporte(TextEditingController c,String titulo,{bool editable=true,ValueChanged<String>? onChanged})=>
    TextField(controller:c,readOnly:!editable||trabajando,
      keyboardType:TextInputType.number,inputFormatters:[TextInputFormatter.withFunction((oldValue,newValue)=>RegExp(r'^\d{0,13}$').hasMatch(newValue.text)?newValue:oldValue)],
      onChanged:onChanged,decoration:InputDecoration(labelText:titulo,isDense:true,border:const OutlineInputBorder()));
  Widget _resumenPropuestaFinanciera(Map<String,dynamic>? actual){
    final c=_mapa(_mapa(actual?['detalle'])['clasificacion_inversion']);
    return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
      Text('Propuesta V${actual?['numero_version']} · Inversión ${pesos(actual?['total_inversion'])}',style:TextStyle(color:Global.text,fontWeight:FontWeight.w700)),
      if(c.isNotEmpty)...[const SizedBox(height:10),_resumenClasificacion(c)],
      const SizedBox(height:12),
    ]);
  }
  ColorScheme get _coloresOpciones => Theme.of(context).colorScheme.copyWith(
    primary:Global.primary,onSurface:Global.text,
    onSurfaceVariant:Global.textSecondary,surface:Global.container);

  Widget _pasos() => LayoutBuilder(builder:(context,c){
    return SingleChildScrollView(scrollDirection:Axis.horizontal,child:SizedBox(
      width:c.maxWidth<740?740:c.maxWidth,
      child:Row(children:List.generate(8,(index){
        final n=index+1,hecho=n<paso,actual=n==paso;
        final esDemo=pasoReal==7&&simulacionDisponible&&n>=7;
        final color=esDemo?Colors.orange.shade800:n<=paso?Global.primary:Global.textSecondary;
        return Expanded(child:Column(mainAxisSize:MainAxisSize.min,children:[
          Row(children:[Expanded(child:Divider(color:index==0?Colors.transparent:color.withOpacity(.35))),
            CircleAvatar(radius:13,backgroundColor:hecho?color:Global.container,
              child:hecho?const Icon(Icons.check,color:Colors.white,size:14):
                Text('$n',style:TextStyle(color:color,fontSize:12,fontWeight:actual?FontWeight.bold:FontWeight.normal))),
            Expanded(child:Divider(color:index==7?Colors.transparent:color.withOpacity(.35)))]),
          const SizedBox(height:5),
          Text(esDemo?(n==7?'Viabilidad DEMO':'Cierre DEMO'):etiquetas[index],style:TextStyle(color:color,fontSize:10,fontWeight:actual?FontWeight.bold:FontWeight.normal),
            maxLines:1,overflow:TextOverflow.ellipsis),
        ]));
      }))));
  });
  Widget _producto(Map<String,dynamic> l,{bool listaOriginal=false}){
    final desde=listaOriginal?_texto(l['activo_nombre'],'Activo'):_texto(l['activo_nombre'],'Activo');
    final hacia=listaOriginal?_texto(l['nombre_producto'],'Producto por elegir'):_texto(l['producto_nombre'],'Producto');
    final precio=listaOriginal?l['precio_base']:l['precio_unitario'];
    final cantidad=_numero(l['cantidad']);
    final subtotal=listaOriginal?(num.tryParse('$precio')??0)*cantidad:l['subtotal'];
    final proveedor=_texto(listaOriginal?l['nombre_proveedor']:l['proveedor_nombre'],'Proveedor sin registrar');
    final ahorro=l['ahorro_estimado_anual'];
    final control=_mapa(_mapa(ultima?['detalle'])['control_ra05']);
    final recurso=_texto(l['unidad_ahorro'])=='kWh/anio'?'energia':'agua';
    final pendiente=_mapa(control[recurso])['estado']=='requiere_revision'||(control['requiere_revision']==true&&!['energia','agua'].any((k)=>_mapa(control[k])['estado']=='requiere_revision'));
    return Padding(padding:const EdgeInsets.symmetric(vertical:8),child:Column(
      crossAxisAlignment:CrossAxisAlignment.start,children:[
        if(l['id_item'] != null) ...[CatalogProductPhoto(idItem:l['id_item'],nombre:hacia,height:105),const SizedBox(height:8)],
        Text('$desde  →  $hacia',style:TextStyle(fontWeight:FontWeight.w600,color:Global.text)),
        Text('Proveedor: $proveedor',style:TextStyle(color:Global.textSecondary,fontSize:12)),
        Text('$cantidad unidad(es) · ${pesos(precio)} por unidad · Subtotal ${pesos(subtotal)}',
          style:TextStyle(color:Global.textSecondary,fontSize:12)),
        if(!listaOriginal) Text('Estado ambiental: ${_texto(l['estado_ambiental'],'pendiente_dato')}',
          style:TextStyle(color:Global.textSecondary,fontSize:12)),
        if(ahorro!=null && !listaOriginal && !pendiente) Text('Ahorro técnico estimado anual: $ahorro ${_texto(l['unidad_ahorro'])}',
          style:TextStyle(color:Global.textSecondary,fontSize:12)),
      ]));
  }
  Map<String,dynamic>? get ultima => _lista(info['propuestas']).isEmpty?null:_lista(info['propuestas']).first;
  Map<String,dynamic>? get presentada {
    for(final p in _lista(info['propuestas'])) {if(p['estado']=='presentada')return p;}
    return null;
  }
  Map<String,dynamic>? get cierre => info['cierre'] is Map?_mapa(info['cierre']):null;
  Widget _contenido(){
    final prop=ultima,actual=presentada;
    if(paso==3){
      final items = seleccion;
      num totalEstimado = 0;
      int equiposConProducto = 0;
      int pendientesSeleccion = 0;
      int elegibles = 0;
      int pendientesElegibilidad = 0;
      final beneficios = <Map<String,String>>[];
      bool pendienteRA05(String r)=>_mapa(controlSeleccion[r])['estado']=='requiere_revision'||(controlSeleccion['requiere_revision']==true&&!['energia','agua'].any((k)=>_mapa(controlSeleccion[k])['estado']=='requiere_revision'));
      final alertaRA05=seleccionV3&&['energia','agua'].any(pendienteRA05);

      for(final l in items){
        final cantidad = _numero(l['cantidad']) <= 0 ? 1 : _numero(l['cantidad']);
        final precioBase = num.tryParse('${l['precio_base']}') ?? num.tryParse('${l['precio_unitario']}') ?? 0;
        final subtotal = num.tryParse('${l['subtotal']}');
        totalEstimado += subtotal != null && subtotal > 0 ? subtotal : precioBase * cantidad;
        if(l['id_item'] != null){
          equiposConProducto+=cantidad;
        }else{
          pendientesSeleccion++;
        }
        final ahorro = num.tryParse(_texto(l['ahorro_estimado_anual']));
        final unidad = _texto(l['unidad_ahorro']);
        final estado = _texto(l['estado_ambiental']).toLowerCase();
        if(estado == 'elegible' && seleccionV3){
          final m=_mapa(l['metricas']);
          for(final dato in [['reduccion_energia','kWh/mes'],['reduccion_agua','m³/mes']]){
            if(pendienteRA05(dato[0]=='reduccion_energia'?'energia':'agua'))continue;
            final val=num.tryParse('${m[dato[0]]}');
            if(val!=null&&val.isFinite&&val>0)beneficios.add({'titulo':_texto(l['activo_nombre'],'Activo'),'valor':'${NumberFormat('#,##0.##','es_CO').format(val)} ${dato[1]}'});
          }
        }else if(estado == 'elegible' && ahorro != null && ahorro.isFinite && ahorro > 0 && unidad.isNotEmpty){
          beneficios.add({
            'titulo': _texto(l['activo_nombre'],'Activo'),
            'valor': '$ahorro $unidad',
          });
        }
        if(estado == 'elegible'){
          elegibles++;
        }else{
          pendientesElegibilidad++;
        }
      }

      for(final l in adicionalesEvaluados){
        if(l['tipo_linea']=='expansion'){
          if(l['estado_ambiental']=='elegible'){elegibles++;}else{pendientesElegibilidad++;}
        }
      }

      Widget indicador(String titulo, String valor, {String? detalle, bool compacto=false}) {
        return Container(
          width: 220,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Global.container,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: Global.textSecondary.withOpacity(.18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: TextStyle(color: Global.textSecondary, fontSize: 12, fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            Text(valor, style: TextStyle(color: Global.text, fontSize: compacto ? 18 : 24, fontWeight: FontWeight.w800)),
            if (detalle != null && detalle.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(detalle, style: TextStyle(color: Global.textSecondary, fontSize: 12, height: 1.25)),
            ]
          ]),
        );
      }

      Widget bloque(String titulo, List<Widget> children) {
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(top: 14),
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Global.container,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: Global.textSecondary.withOpacity(.18)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: TextStyle(color: Global.text, fontSize: 16, fontWeight: FontWeight.w800)),
            const SizedBox(height: 12),
            ...children,
          ]),
        );
      }

      String importeRecurso(Map<String,dynamic> l,String recurso) {
        final valor=_mapa(_mapa(l['ra07'])[recurso])['ahorro_cop_mes'];
        if(valor is! num || !valor.isFinite) return 'No disponible';
        return '\$${NumberFormat('#,##0.##','es_CO').format(valor)}';
      }

      Widget resumenIntervencion(Map<String,dynamic> l) {
        final cantidad = _numero(l['cantidad']) <= 0 ? 1 : _numero(l['cantidad']);
        final precioBase = num.tryParse('${l['precio_base']}') ?? num.tryParse('${l['precio_unitario']}') ?? 0;
        final subtotal = num.tryParse('${l['subtotal']}');
        final valor = subtotal != null && subtotal > 0 ? subtotal : precioBase * cantidad;
        final tieneProducto = l['id_item'] != null;
        return Container(
          width: double.infinity,
          margin: const EdgeInsets.only(bottom: 10),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: Global.bg,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Global.textSecondary.withOpacity(.14)),
          ),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(_texto(l['activo_nombre'],'Activo del diagnóstico'),
              style: TextStyle(color: Global.text, fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            if(tieneProducto) ...[CatalogProductPhoto(idItem:l['id_item'],nombre:_texto(l['nombre_producto'],'Producto'),height:110),const SizedBox(height:8)],
            Text(tieneProducto ? _texto(l['nombre_producto'],'Producto seleccionado') : 'Sin tecnología seleccionada',
              style: TextStyle(color: Global.textSecondary, fontSize: 13, height: 1.3)),
            const SizedBox(height: 10),
            Wrap(spacing: 16, runSpacing: 8, children: [
              Text('Proveedor: ${_texto(l['nombre_proveedor'],'Pendiente')}',
                style: TextStyle(color: Global.textSecondary, fontSize: 12)),
              Text('Cantidad: $cantidad', style: TextStyle(color: Global.textSecondary, fontSize: 12)),
              Text('Inversión estimada: ${pesos(valor)}',
                style: TextStyle(color: Global.text, fontSize: 12, fontWeight: FontWeight.w700)),
              if(seleccionV3&&!alertaRA05) Text('Ahorro mensual: ${_mapa(l['metricas'])['ahorro_economico_mensual']==null?'No disponible':pesos(_mapa(l['metricas'])['ahorro_economico_mensual'])}',style:TextStyle(color:Global.primary,fontSize:12,fontWeight:FontWeight.w600)),
              if(seleccionV3&&alertaRA05&&l['estado_ambiental']=='elegible')
                for(final r in ['energia','agua'])
                  if(!pendienteRA05(r)&&_mapa(l['ra07'])[r] is Map)
                    Text('Ahorro mensual de ${r=='energia'?'energía':'agua'}: ${importeRecurso(l,r)}',style:TextStyle(color:Global.primary,fontSize:12,fontWeight:FontWeight.w600)),
            ]),
          ]),
        );
      }

      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Propuesta de inversión verde', style: TextStyle(color: Global.text, fontSize: 20, fontWeight: FontWeight.w800)),
        const SizedBox(height:6),
        Text('Aquí se consolida la inversión estimada y la justificación básica de la intervención antes de generar el borrador en PDF.',
          style: TextStyle(color: Global.textSecondary, fontSize: 13, height: 1.35)),
        const SizedBox(height:14),
        if(alertaRA05) ...[
          Container(width:double.infinity,padding:const EdgeInsets.all(14),
            decoration:BoxDecoration(color:Global.container,borderRadius:BorderRadius.circular(12),border:Border.all(color:Colors.orange.withOpacity(.65))),
            child:Row(crossAxisAlignment:CrossAxisAlignment.start,children:[
              const Icon(Icons.warning_amber_rounded,color:Colors.orange),const SizedBox(width:10),
              Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
                for(final r in ['energia','agua']) if(pendienteRA05(r))
                  Text('${r=='energia'?'Energía':'Agua'}: Ahorro estimado pendiente de validación técnica.',style:const TextStyle(color:Colors.orange,fontWeight:FontWeight.w700)),
                const SizedBox(height:4),
                Text('La propuesta comercial puede continuar.',style:TextStyle(color:Global.text,fontSize:12)),
              ])),
            ])),
          const SizedBox(height:12),
        ],
        Wrap(spacing:12, runSpacing:12, children:[
          indicador('Inversión estimada', seleccionV3&&clasificacion.isNotEmpty?pesos(clasificacion['total_inversion']):adicionales.isEmpty?pesos(totalEstimado):'Pendiente', detalle:'Suma de los productos y costos incluidos, con precio vigente de catálogo.'),
          if(seleccionV3&&!alertaRA05) indicador('Ahorro mensual de reemplazos',resumenSeleccion['ahorro_economico_mensual']==null?'No disponible':pesos(resumenSeleccion['ahorro_economico_mensual'])),
          indicador(seleccionV3?'Unidades a reemplazar':'Equipos por intervenir', '$equiposConProducto', detalle: pendientesSeleccion > 0 ? '$pendientesSeleccion pendiente(s) de selección.' : seleccionV3?'No incluye las unidades de expansión.':'Todos los equipos tienen tecnología propuesta.'),
          indicador('Beneficio ambiental',
            beneficios.isEmpty ? (alertaRA05?'Pendiente de validación técnica':'Sin cálculo disponible') :
              (beneficios.length == 1 ? beneficios.first['valor']! : '${beneficios.length} ahorros estimados'),
            detalle: beneficios.isEmpty
              ? 'No hay datos de ahorro en la selección recibida. No significa que el beneficio sea cero.'
              : (beneficios.length == 1
                ? 'Estimación registrada para un activo; consultar su soporte técnico.'
                : 'Consulta cada activo: no se suman ahorros con unidades diferentes.'),
            compacto: true),
        ]),
        bloque('Resumen de las intervenciones',[
          if(items.isEmpty)
            Text(seleccionV3&&confirmadaV3?'Sin reemplazos incluidos. Agrega los equipos de expansión en la siguiente sección.':'Todavía no hay productos confirmados para esta propuesta.', style: TextStyle(color: Global.textSecondary))
          else
            for(final l in items) resumenIntervencion(l),
        ]),
        if(seleccionV3) bloque('Expansión y productos adicionales',[
          Text('Agrega equipos para ampliar el negocio, costos necesarios de instalación o productos no verdes del proyecto. Se guardan al generar el borrador.',style:TextStyle(color:Global.textSecondary,fontSize:13)),
          const SizedBox(height:10),
          for(int i=0;i<adicionales.length;i++) _detalleAdicional(i),
          if(evaluandoInversion||abriendoCatalogo)const LinearProgressIndicator(),
          if(errorInversion!=null)Wrap(crossAxisAlignment:WrapCrossAlignment.center,children:[Text(errorInversion!,style:const TextStyle(color:Colors.red)),TextButton(onPressed:()=>_evaluarAdicionales(),child:const Text('Reintentar'))]),
          OutlinedButton.icon(onPressed:!confirmadaV3||trabajando||abriendoCatalogo||evaluandoInversion?null:()=>_editarAdicional(),icon:const Icon(Icons.add),label:const Text('Añadir producto o costo')),
        ]),
        if(seleccionV3&&clasificacion.isNotEmpty) bloque('Clasificación de la inversión',[_resumenClasificacion()]),
        bloque('Impacto ambiental esperado',[
          if(beneficios.isEmpty)
            Text('Aún no hay ahorros técnicos consolidados para mostrar en este paso. El borrador mantendrá estos datos como pendientes cuando no exista soporte.',
              style: TextStyle(color: Global.textSecondary, fontSize: 13, height: 1.35))
          else ...[
            for(final b in beneficios)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Expanded(child: Text(b['titulo']!, style: TextStyle(color: Global.text, fontWeight: FontWeight.w600))),
                  const SizedBox(width: 12),
                  Text(b['valor']!, style: TextStyle(color: Global.primary, fontWeight: FontWeight.w700)),
                ]),
              ),
          ],
          const SizedBox(height: 10),
          Text(
            elegibles > 0 || pendientesElegibilidad > 0
              ? 'Elegibilidad ambiental: $elegibles registrada(s) como elegible(s) y $pendientesElegibilidad pendiente(s) de validar.'
              : 'La elegibilidad ambiental se mostrará aquí cuando exista información registrada para las tecnologías seleccionadas.',
            style: TextStyle(color: Global.textSecondary, fontSize: 12, height: 1.3),
          ),
        ]),
        bloque('Justificación y condiciones',[
          Text('• La propuesta se arma con los equipos seleccionados en el diagnóstico y con los precios vigentes del catálogo.',
            style: TextStyle(color: Global.textSecondary, fontSize: 13, height: 1.35)),
          const SizedBox(height: 6),
          Text('• Los beneficios ambientales y de ahorro solo se muestran cuando existe un dato técnico registrado en el proceso.',
            style: TextStyle(color: Global.textSecondary, fontSize: 13, height: 1.35)),
          const SizedBox(height: 6),
          Text('• El paso siguiente genera un borrador que servirá como base del documento formal en PDF.',
            style: TextStyle(color: Global.textSecondary, fontSize: 13, height: 1.35)),
        ]),
        const SizedBox(height:12),
        if(seleccionV3 && !confirmadaV3) Text('Vuelve a editar y confirmar la selección para vincular su evaluación V3.',style:TextStyle(color:Global.textSecondary,fontSize:12)),
        if(seleccionV3&&clasificacion.isNotEmpty&&clasificacion['puede_confirmarse']!=true) Text('Incluye al menos un activo verde elegible y resuelve los productos adicionales pendientes.',style:const TextStyle(color:Colors.orange,fontSize:12)),
        _campo(observacion,'Observación (opcional)'),const SizedBox(height:10),
        Wrap(spacing:10,runSpacing:8,children:[
          _boton('Editar selección',_volverSeleccion,principal:false),
          _boton('Generar borrador',seleccionV3&&(!confirmadaV3||evaluandoInversion||abriendoCatalogo||clasificacion['puede_confirmarse']!=true)?null:()=>_accion('/propuesta',{'observacion':observacion.text,if(seleccionV3)'lineas_adicionales':adicionales})),
        ])
      ]);
    }

    if(paso==4){
      final d=_mapa(prop?['detalle']);
      final bytes=vistaPreviaBytes;
      final tieneBorrador=prop != null && prop['estado']=='borrador';
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Revisar y emitir propuesta',
          style:TextStyle(color:Global.text,fontSize:21,fontWeight:FontWeight.w800)),
        const SizedBox(height:7),
        Text(_texto(d['nombre_mipyme'],_texto(widget.proceso['nombre_mipyme'],'Empresa')),
          style:TextStyle(color:Global.text,fontSize:14)),
        const SizedBox(height:14),
        if(cargandoVistaPrevia) ...[
          const LinearProgressIndicator(),
          const SizedBox(height:10),
          Text('Preparando el PDF real para revisi\u00f3n...',
            style:TextStyle(color:Global.textSecondary)),
        ] else if(errorVistaPrevia!=null) ...[
          Text(errorVistaPrevia!,style:const TextStyle(color:Colors.red)),
          const SizedBox(height:8),
          if(tieneBorrador) _boton('Reintentar vista previa',()=>_actualizarVistaPrevia(prop!),principal:false),
        ] else if(bytes!=null && vistaPreviaId==_numero(prop?['id_propuesta'])) ...[
          if(d['referencia_evaluacion_v3']!=null) ...[_validacionEmision(d),const SizedBox(height:12)],
          SizedBox(
            height:(MediaQuery.sizeOf(context).height*0.74).clamp(520.0,860.0).toDouble(),
            child:_modalPresentacionAbierto
              ? const SizedBox.expand()
              : VisorPdfFve(
                  key:ValueKey('fve-vista-previa-${vistaPreviaId}'),
                  bytes:bytes,
                  nombreArchivo:'FVE_${idProceso}_V${prop?['numero_version']}_vista-previa.pdf',
                ),
          ),
        ] else ...[
          Text(tieneBorrador ? 'La vista previa se generar\u00e1 autom\u00e1ticamente.' :
            'No hay un borrador disponible para revisar.',
            style:TextStyle(color:Global.textSecondary)),
        ],
        const SizedBox(height:14),
        Wrap(spacing:10,runSpacing:10,children:[
          _boton('Volver a propuesta',tieneBorrador ? ()=>_accion('/volver-propuesta') : null,principal:false),
          _boton('Actualizar vista previa',tieneBorrador && !cargandoVistaPrevia
            ? ()=>_actualizarVistaPrevia(prop!) : null,principal:false),
          _boton('Presentar y generar PDF definitivo',
            tieneBorrador && !cargandoVistaPrevia && vistaPreviaBytes!=null && vistaPreviaId==_numero(prop?['id_propuesta']) && errorVistaPrevia==null
              ? _confirmarPresentacion : null),
        ]),
        const SizedBox(height:8),
        Text('La vista previa no presenta ni modifica la propuesta. Al emitirla, la versi\u00f3n quedar\u00e1 registrada como inmutable.',
          style:TextStyle(color:Global.textSecondary,fontSize:12)),
      ]);
    }
    if(paso==5){
      final idPropuesta=_numero(actual?['id_propuesta']);
      final decisionActual=_registroDePropuesta('decisiones',actual);
      final reanudada=_decisionReanudada(idPropuesta);
      final suspendida=decisionActual['decision']=='suspendido' && !reanudada;
      final seleccion=decisionElegida;
      final requiereMotivo=seleccion=='suspendido' || seleccion=='desinteresado';
      final explicacion=seleccion=='interesado'
        ? 'El interés quedará registrado. La financiación continúa como prototipo, pendiente de reglas de negocio.'
        : seleccion=='suspendido'
          ? 'La negociación permanecerá en este paso hasta que se reanude.'
          : 'Se registrará el desistimiento y el proceso pasará al cierre.';

      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        Text('Decisión del cliente',style:TextStyle(color:Global.text,fontSize:20,fontWeight:FontWeight.w800)),
        const SizedBox(height:12),
        Container(
          width:double.infinity,
          padding:const EdgeInsets.all(16),
          decoration:BoxDecoration(
            color:Global.bg,
            borderRadius:BorderRadius.circular(12),
            border:Border.all(color:Global.textSecondary.withOpacity(.18)),
          ),
          child:Wrap(spacing:28,runSpacing:13,crossAxisAlignment:WrapCrossAlignment.center,children:[
            Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
              Text('EMPRESA',style:TextStyle(color:Global.textSecondary,fontSize:10,fontWeight:FontWeight.w700,letterSpacing:.6)),
              const SizedBox(height:5),
              Text(_texto(widget.proceso['nombre_mipyme'],'Empresa'),
                style:TextStyle(color:Global.text,fontSize:15,fontWeight:FontWeight.w700)),
            ]),
            Column(crossAxisAlignment:CrossAxisAlignment.start,mainAxisSize:MainAxisSize.min,children:[
              Text('PROPUESTA V${actual?['numero_version'] ?? '-'}',
                style:TextStyle(color:Global.textSecondary,fontSize:10,fontWeight:FontWeight.w700,letterSpacing:.6)),
              const SizedBox(height:5),
              Text(pesos(actual?['total_inversion']),
                style:TextStyle(color:Global.text,fontSize:19,fontWeight:FontWeight.w800)),
            ]),
            if(actual!=null)
              OutlinedButton.icon(
                onPressed:trabajando?null:()=>_descargar(actual),
                icon:const Icon(Icons.picture_as_pdf_outlined,size:18),
                label:const Text('Descargar PDF'),
              ),
          ]),
        ),
        const SizedBox(height:24),
        if(suspendida)...[
          Text('La negociación está suspendida.',
            style:TextStyle(color:Global.text,fontSize:16,fontWeight:FontWeight.w700)),
          const SizedBox(height:7),
          Text('Cuando el cliente tome una nueva decisión, reanuda el proceso para registrarla.',
            style:TextStyle(color:Global.textSecondary,fontSize:13)),
          const SizedBox(height:16),
          _boton('Reanudar negociación',_reanudarDecision),
        ] else ...[
          Text('¿Qué decidió el cliente después de revisar la propuesta?',
            style:TextStyle(color:Global.text,fontSize:17,fontWeight:FontWeight.w800,height:1.25)),
          const SizedBox(height:7),
          Text('Selecciona la respuesta manifestada por el cliente.',
            style:TextStyle(color:Global.textSecondary,fontSize:13)),
          const SizedBox(height:15),
          SelectorOpcionesFve(valor:seleccion,colores:_coloresOpciones,
            opciones:const {'interesado':'Desea continuar','suspendido':'Prefiere esperar','desinteresado':'No desea continuar'},
            descripciones:const {'interesado':'Manifiesta interés en continuar con la propuesta.',
              'suspendido':'Necesita más tiempo antes de tomar una decisión.',
              'desinteresado':'Decidió no seguir adelante con esta propuesta.'},
            onChanged:trabajando?null:(valor)=>setState((){decisionElegida=valor;errorDecision=null;})),
          if(seleccion!=null)...[
            const SizedBox(height:18),
            if(seleccion!='interesado') ...[
              Text('Al registrar esta respuesta',
                style:TextStyle(color:Global.text,fontSize:13,fontWeight:FontWeight.w700)),
              const SizedBox(height:5),
            ],
            Text(explicacion,style:TextStyle(color:Global.textSecondary,fontSize:13,height:1.35)),
            const SizedBox(height:16),
            TextField(
              controller:motivoDecision,
              maxLines:3,
              maxLength:1500,
              onChanged:(_){if(errorDecision!=null)setState(()=>errorDecision=null);},
              decoration:InputDecoration(
                labelText:requiereMotivo?'Motivo expresado por el cliente (obligatorio)':'Observaciones del cliente (opcional)',
                alignLabelWithHint:true,
                border:const OutlineInputBorder(),
              ),
            ),
            if(errorDecision!=null)...[
              const SizedBox(height:5),
              Text(errorDecision!,style:const TextStyle(color:Colors.red,fontSize:12)),
            ],
            const SizedBox(height:9),
            FilledButton(
              onPressed:trabajando || actual==null ? null : _registrarDecision,
              child:Text(seleccion=='interesado'?'Registrar interés y continuar':
                seleccion=='suspendido'?'Registrar suspensión':'Confirmar desistimiento'),
            ),
          ]else...[
            const SizedBox(height:13),
            Text('Elige una respuesta para habilitar su registro.',
              style:TextStyle(color:Global.textSecondary,fontSize:12)),
          ],
        ],
      ]);
    }
    if(paso==6){
      final total=_numero(actual?['total_inversion']);
      final rp=_importe(propios.text),cs=_importe(solicitado.text);
      final valida=actual!=null&&rp!=null&&cs!=null&&rp+cs==total&&
        (modalidad=='mixta'?rp>0&&cs>0:modalidad=='recursos_propios'?rp==total&&cs==0:rp==0&&cs==total);
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _resumenPropuestaFinanciera(actual),
        const Text('Plan de financiación previsto. No es una solicitud radicada ni una aprobación de crédito.',style:TextStyle(fontSize:12)),
        const SizedBox(height:12),
        SelectorOpcionesFve(valor:modalidad,colores:_coloresOpciones,
          decoration:const InputDecoration(labelText:'Modalidad',isDense:true,border:OutlineInputBorder()),
          opciones:const {'recursos_propios':'Recursos propios','credito_finanfuturo':'Crédito Finanfuturo','mixta':'Financiación mixta'},
          descripciones:const {'recursos_propios':'Cubrir la inversión con recursos propios.',
            'credito_finanfuturo':'Cubrir la inversión mediante crédito Finanfuturo.',
            'mixta':'Combinar recursos propios y crédito.'},
          onChanged:trabajando?null:(x){
          setState(() {modalidad=x??modalidad;
            if(modalidad=='recursos_propios'){propios.text='$total';solicitado.text='0';}
            if(modalidad=='credito_finanfuturo'){propios.text='0';solicitado.text='$total';}
            if(modalidad=='mixta'&&(_importe(propios.text)==0||_importe(solicitado.text)==0)){propios.clear();solicitado.clear();}
          });
        }),
        const SizedBox(height:8),_campoImporte(propios,'Recursos propios previstos (COP)',editable:modalidad=='mixta',onChanged:(t){
          setState((){final v=_importe(t);solicitado.text=v!=null&&v<=total?'${total-v}':'';});
        }),
        const SizedBox(height:8),_campoImporte(solicitado,'Crédito requerido (COP)',editable:false),
        const SizedBox(height:8),
        if(!valida)Text('Los montos deben cubrir el total. La modalidad mixta requiere aportes de ambas fuentes.',style:const TextStyle(color:Colors.orange)),
        if(valida)Text('Total previsto por la modalidad: ${pesos(total)}',style:TextStyle(color:Global.primary,fontWeight:FontWeight.w600)),
        const SizedBox(height:8),_campo(observacion,'Observación (opcional)'),
        const SizedBox(height:10),
        _boton('Guardar plan de financiación',!valida?null:()=>_accion('/financiacion',{
          'modalidad':modalidad,'recursos_propios':rp,'credito_solicitado':cs,'observacion':observacion.text,
        })),
      ]);
    }
    if(paso==7){
      final fin=_registroDePropuesta('financiaciones',actual);
      final solicitadoMonto=_numero(fin['credito_solicitado']);
      final propiosMonto=_numero(fin['recursos_propios']);
      final usaCredito=solicitadoMonto>0;
      final parcial=_importe(aprobado.text);
      final escenario=usaCredito?credito:'no_aplica';
      final monto=escenario=='completo'?solicitadoMonto:escenario=='parcial'?(parcial??0):0;
      final valida=fin.isNotEmpty&&(!usaCredito||escenario!='parcial'||(parcial!=null&&parcial>0&&parcial<solicitadoMonto));
      final sim=simulacion;
      final falta=propiosMonto+solicitadoMonto-(propiosConfirmados?propiosMonto:0)-monto;
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _resumenPropuestaFinanciera(actual),
        Text('Integración con Linix · Próximamente',style:TextStyle(color:Global.primary,fontWeight:FontWeight.w700,fontSize:16)),
        const SizedBox(height:6),
        const Text('El resultado crediticio real estará disponible cuando se integre Linix. No se registran aprobaciones desde Finanzas Verdes.'),
        const SizedBox(height:8),
        Text('Crédito requerido: ${pesos(solicitadoMonto)} · Resultado real: no disponible'),
        if(simulacionDisponible&&fin.isNotEmpty)...[
          const Divider(),
          Text('Simulador de viabilidad · SOLO DEMO',style:TextStyle(color:Global.primary,fontWeight:FontWeight.w700,fontSize:16)),
          const Text('Escenario ficticio. No proviene de Linix ni acredita recursos propios, aprobación o desembolso.',style:TextStyle(fontSize:12)),
          if(propiosMonto>0)CheckboxListTile(contentPadding:EdgeInsets.zero,value:propiosConfirmados,
            title:const Text('Simular disponibilidad de recursos propios'),
            onChanged:trabajando?null:(x)=>setState(()=>propiosConfirmados=x==true)),
          if(usaCredito)...[
            const SizedBox(height:8),
            SelectorOpcionesFve(valor:['pendiente','completo','parcial','rechazado'].contains(credito)?credito:'pendiente',
              colores:_coloresOpciones,
              decoration:const InputDecoration(labelText:'Escenario ficticio de crédito',border:OutlineInputBorder()),
              opciones:const {'pendiente':'Sin respuesta simulada','completo':'Aprobación completa simulada',
                'parcial':'Aprobación parcial simulada','rechazado':'Rechazo simulado'},
              onChanged:trabajando?null:(x)=>setState((){credito=x??'pendiente';aprobado.text='0';})),
            if(escenario=='parcial')...[
              const SizedBox(height:8),_campoImporte(aprobado,'Monto parcial ficticio (COP)',onChanged:(_)=>setState((){})),
              if(!valida)const Text('Indica un monto positivo inferior al crédito requerido.',style:TextStyle(color:Colors.orange)),
            ],
          ],
          const SizedBox(height:10),
          Text('Recursos propios simulados: ${pesos(propiosConfirmados?propiosMonto:0)}'),
          Text('Crédito simulado: ${pesos(monto)}'),
          if(valida)Text('Monto pendiente por cubrir (simulado): ${pesos(falta)}',style:TextStyle(color:falta==0?Global.primary:Colors.orange,fontWeight:FontWeight.w700)),
          const SizedBox(height:10),
          Wrap(spacing:10,runSpacing:8,children:[
            _boton('Ejecutar simulación',!valida?null:()=>_accion('/viabilidad',{
              'simulacion':true,'escenario':escenario,'recursos_propios_confirmados':propiosMonto>0&&propiosConfirmados,
              if(escenario=='parcial')'monto_parcial':parcial,
            })),
            if(sim['puede_reformular']==true&&sim['finalizada']!=true)
              _boton('Reformular propuesta (DEMO)',()=>_accion('/reformular',{'simulacion':true}),principal:false),
          ]),
          if(sim.isNotEmpty)...[
            const SizedBox(height:8),
            Text('Última simulación guardada: ${pesos(_mapa(sim['cobertura_simulada'])['faltante'])} pendientes. La reformulación utiliza este escenario guardado.',style:TextStyle(color:Global.textSecondary,fontSize:12)),
          ],
        ],
      ]);
    }
    if(paso==8){
      if(cierre!=null){
        final nombre=cierre?['tipo_cierre']=='aceptada'?'Negociación aceptada (registro anterior a la integración)':'Negociación desistida';
        return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
          Text(nombre,style:TextStyle(color:Global.text,fontSize:17,fontWeight:FontWeight.bold)),
          if(actual!=null)_resumenPropuestaFinanciera(actual),
          if(cierre?['tipo_cierre']=='aceptada')const Text('Registro histórico. No equivale a una confirmación de Linix ni acredita desembolso, compra o cartera verde verificada.'),
          if(actual!=null)_boton('Descargar propuesta emitida',()=>_descargar(actual),principal:false),
        ]);
      }
      final sim=simulacion;
      final cobertura=_mapa(sim['cobertura_simulada']);
      return Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
        _resumenPropuestaFinanciera(actual),
        Text('Cierre financiero efectivo · Próximamente',style:TextStyle(color:Global.primary,fontWeight:FontWeight.w700,fontSize:16)),
        const Text('Pendiente de integración con Linix. No se genera ningún cierre financiero real.'),
        if(simulacionDisponible&&sim['estado']=='viable_simulado')...[
          const Divider(),
          Text(sim['finalizada']==true?'Recorrido simulado finalizado · SOLO DEMO':'Cierre simulado · SOLO DEMO',style:TextStyle(color:Global.primary,fontWeight:FontWeight.w700,fontSize:16)),
          Text('Recursos propios simulados: ${pesos(cobertura['recursos_propios_confirmados'])}'),
          Text('Crédito simulado: ${pesos(cobertura['credito_aprobado'])}'),
          Text('Monto pendiente simulado: ${pesos(cobertura['faltante'])}'),
          const SizedBox(height:10),
          const Text('No constituye una aprobación de crédito, desembolso, compra ni cartera verde. El proceso real queda pendiente de integración.'),
          const SizedBox(height:10),
          Wrap(spacing:10,runSpacing:8,children:[
            if(sim['puede_simular_cierre']==true)_boton('Finalizar recorrido simulado',()=>_accion('/aceptar',{'simulacion':true})),
            _boton('Volver al simulador',()=>setState(()=>editarSimulacion=true),principal:false),
          ]),
        ],
      ]);
    }
    return const Text('El proceso todavía no está en una etapa comercial.');
  }
  @override Widget build(BuildContext context) => Obx(() => ColoredBox(
    color: Global.bg,
    child: _buildVista(context),
  ));

  Widget _buildVista(BuildContext context){
    final p=widget.proceso;
    return Column(children:[
      Container(color:Global.container,padding:const EdgeInsets.symmetric(horizontal:12,vertical:5),
        child:Row(children:[
          IconButton(tooltip:'Volver',onPressed:widget.onBack,icon:const Icon(Icons.arrow_back)),
          const SizedBox(width:4),Expanded(child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Text(pasoReal==7&&paso==8?'Negociación verde · Paso 8 simulado (DEMO)':'Negociación verde · Paso $paso de 8',style:TextStyle(color:Global.text,fontSize:17,fontWeight:FontWeight.bold)),
            Text(_texto(p['nombre_mipyme'],'Empresa'),maxLines:1,overflow:TextOverflow.ellipsis,
              style:TextStyle(color:Global.textSecondary,fontSize:12)),
          ])),
          IconButton(tooltip:'Actualizar',onPressed:cargando?null:_cargar,icon:const Icon(Icons.refresh)),
        ])),
      Expanded(child:ListView(padding:const EdgeInsets.all(16),children:[
        _pasos(),const SizedBox(height:12),
        Container(padding:const EdgeInsets.all(14),decoration:BoxDecoration(
          color:Global.container,borderRadius:BorderRadius.circular(12),
          border:Border.all(color:Global.textSecondary.withOpacity(.16))),
          child:Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
            Row(children:[
              Expanded(child:Text(pasoReal==7&&paso==8?'Cierre simulado (DEMO)':etiquetas[paso-1],style:TextStyle(color:Global.text,fontWeight:FontWeight.w700,fontSize:16))),
              TextButton(onPressed:widget.onDiagnostico,child:const Text('Ver diagnóstico')),
            ]),const Divider(),
            if(cargando)const LinearProgressIndicator()
            else if(error!=null)...[
              Text(error!,style:const TextStyle(color:Colors.red)),
              const SizedBox(height:8),_boton('Reintentar',_cargar,principal:false),
            ]else _contenido(),
          ])),
        if(!cargando&&error==null&&(_lista(info['historial']).isNotEmpty||_lista(info['propuestas']).isNotEmpty))...[
          const SizedBox(height:8),ExpansionTile(title:const Text('Versiones e historial'),children:[
            for(final prop in _lista(info['propuestas']))
              ListTile(dense:true,title:Text('Propuesta V${prop['numero_version']} · ${_texto(prop['estado'])}'),
                subtitle:Text(pesos(prop['total_inversion'])),
                trailing:prop['estado']=='presentada'?
                  TextButton(onPressed:()=>_descargar(prop),child:const Text('PDF')):null),
            for(final e in _lista(info['historial']))
              ListTile(dense:true,title:Text(tituloHistorialFve(e)),
                subtitle:Text(detalleHistorialFve(e))),
          ])
        ],
      ])),
    ]);
  }
}
