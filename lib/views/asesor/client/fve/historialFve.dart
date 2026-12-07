// Colombia usa UTC-5. No depende de la zona del navegador o del equipo.
String fechaHistorialFve(dynamic valor) {
  final texto=valor?.toString()??'';
  if(!RegExp(r'(?:Z|[+-]\d{2}:?\d{2})$',caseSensitive:false).hasMatch(texto))return 'Fecha no disponible';
  final fecha=DateTime.tryParse(texto);
  if(fecha==null)return 'Fecha no disponible';
  final local=fecha.toUtc().subtract(const Duration(hours:5));
  String dos(int n)=>n.toString().padLeft(2,'0');
  return '${dos(local.day)}/${dos(local.month)}/${local.year} · ${dos(local.hour)}:${dos(local.minute)}';
}
String tituloHistorialFve(Map<String,dynamic> evento){
  final accion=evento['accion']?.toString()??'';
  if(accion=='NEGOCIACION_REANUDADA')return 'Negociación reanudada';
  if(accion!='DECISION_CLIENTE')return accion.replaceAll('_',' ');
  final registro=evento['decision_historial'];
  final detalle=evento['detalle'];
  final decision=registro is Map?registro['decision']:detalle is Map?detalle['decision']:null;
  switch(decision){
    case 'interesado':return 'Cliente desea continuar';
    case 'suspendido':return 'Cliente prefiere esperar';
    case 'desinteresado':return 'Cliente no desea continuar';
    default:return 'Decisión del cliente';
  }
}
String detalleHistorialFve(Map<String,dynamic> evento){
  final fecha=fechaHistorialFve(evento['created_at']);
  final version=evento['numero_version_historial'];
  final cabecera=version==null?fecha:'Propuesta V$version · $fecha';
  final registro=evento['decision_historial'];
  final motivo=registro is Map?registro['observacion']?.toString().trim()??'':'';
  return motivo.isEmpty?cabecera:'$cabecera\nMotivo: $motivo';
}
