import 'package:finanzas_verdes/views/shared/catalog_product_photo.dart';
import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'selectorOpcionesFve.dart';

class DialogoLineaAdicionalFve extends StatefulWidget {
  final List<Map<String, dynamic>> catalogo;
  final Map<String, String> verdes;
  final Map<String, dynamic>? inicial;
  const DialogoLineaAdicionalFve({super.key, required this.catalogo,
    required this.verdes, this.inicial});

  @override
  State<DialogoLineaAdicionalFve> createState() => _DialogoLineaAdicionalFveState();
}

class _DialogoLineaAdicionalFveState extends State<DialogoLineaAdicionalFve> {
  final _form = GlobalKey<FormState>();
  final _busqueda = TextEditingController();
  final _cantidad = TextEditingController(text: '1');
  final _detalle = TextEditingController();
  String tipo = 'expansion';
  String costo = 'instalacion';
  String? vinculo;
  int? idProducto;
  String filtro = '';
  static const _tipos = {'expansion':'Equipo adicional (expansión)',
    'complementario':'Costo complementario necesario','no_verde':'Producto no verde'};
  static const _costos = {'instalacion':'Instalación','materiales':'Materiales',
    'adecuacion_electrica':'Adecuación eléctrica'};
  int? _id(dynamic x) => int.tryParse('$x');
  String _norm(dynamic x) => (x??'').toString().toLowerCase()
    .replaceAll('á','a').replaceAll('é','e').replaceAll('í','i').replaceAll('ó','o').replaceAll('ú','u');
  bool _compatible(Map<String,dynamic> p) => tipo!='complementario' ||
    ['servicio','instalacion','material','materiales','adecuacion electrica'].contains(_norm(p['tipo_item']).trim());
  Map<String,dynamic>? get _producto {
    for(final p in widget.catalogo) {
      if(_id(p['id_item'])==idProducto&&_compatible(p))return p;
    }
    return null;
  }
  @override void initState(){
    super.initState();final l=widget.inicial;
    if(l!=null){
      tipo=_tipos.containsKey(l['tipo'])?l['tipo'].toString():'expansion';
      costo=_costos.containsKey(l['tipo_costo'])?l['tipo_costo'].toString():'instalacion';
      vinculo=widget.verdes.containsKey(l['vinculo_verde'])?l['vinculo_verde'].toString():null;
      idProducto=_id(l['id_item']);_cantidad.text='${l['cantidad']??1}';
      _detalle.text=(l['espacio_instalacion']??l['justificacion']??'').toString();
    }
  }
  @override void dispose(){_busqueda.dispose();_cantidad.dispose();_detalle.dispose();super.dispose();}
  void _confirmar(){
    if(!_form.currentState!.validate()||_producto==null)return;
    Navigator.of(context).pop(<String,dynamic>{'tipo':tipo,'id_item':idProducto,
      'cantidad':int.parse(_cantidad.text.trim()),
      if(tipo=='expansion') 'espacio_instalacion':_detalle.text.trim(),
      if(tipo!='expansion') 'justificacion':_detalle.text.trim(),
      if(tipo=='complementario') ...{'tipo_costo':costo,'vinculo_verde':vinculo}});
  }
  @override Widget build(BuildContext context){
    final lista=widget.catalogo.where((p)=>_compatible(p)&&
      _norm('${p['nombre']} ${p['nombre_proveedor']} ${p['tipo_item']}').contains(_norm(filtro))).toList();
    final p=_producto;
    final colores=Theme.of(context).colorScheme.copyWith(primary:Global.primary,
      onSurface:Global.text,onSurfaceVariant:Global.textSecondary,surface:Global.container);
    final moneda=NumberFormat.currency(locale:'es_CO',symbol:r'$',decimalDigits:0);
    return AlertDialog(
      title:Text(widget.inicial==null?'Añadir producto o costo':'Editar línea adicional'),
      content:SizedBox(width:540,child:SingleChildScrollView(child:Form(key:_form,child:
        Column(mainAxisSize:MainAxisSize.min,crossAxisAlignment:CrossAxisAlignment.stretch,children:[
          SelectorOpcionesFve(valor:tipo,opciones:_tipos,colores:colores,
            decoration:const InputDecoration(labelText:'Tipo de línea'),
            onChanged:(v){if(v!=null)setState((){tipo=v;if(_producto==null)idProducto=null;_detalle.clear();});}),
          const SizedBox(height:12),
          TextField(controller:_busqueda,onChanged:(v)=>setState(()=>filtro=v),
            decoration:const InputDecoration(labelText:'Buscar en el catálogo',prefixIcon:Icon(Icons.search))),
          const SizedBox(height:6),
          if(p!=null) Container(padding:const EdgeInsets.all(9),decoration:BoxDecoration(
            color:Global.primary.withOpacity(.08),borderRadius:BorderRadius.circular(8)),
            child:Text('${p['nombre']} · ${moneda.format(num.tryParse('${p['precio_base']}')??0)}',
              style:TextStyle(color:Global.text,fontWeight:FontWeight.w600))),
          FormField<int>(key:ValueKey('$tipo-$idProducto'),initialValue:idProducto,
            validator:(_)=>_producto==null?'Selecciona un producto disponible del catálogo.':null,
            builder:(field)=>Column(crossAxisAlignment:CrossAxisAlignment.start,children:[
              SizedBox(height:170,child:lista.isEmpty?Center(child:Text('No hay productos que coincidan.',style:TextStyle(color:Global.textSecondary))):
                ListView.builder(itemCount:lista.length,itemBuilder:(_,i){final a=lista[i];
                  return ListTile(dense:true,selected:_id(a['id_item'])==idProducto,
                    leading:CatalogProductPhoto(idItem:a['id_item'],nombre:'${a['nombre'] ?? 'Producto'}',width:54,height:54),
                    trailing:Icon(_id(a['id_item'])==idProducto?Icons.check_circle:Icons.radio_button_unchecked,color:_id(a['id_item'])==idProducto?Global.primary:Global.textSecondary,size:19),
                    title:Text('${a['nombre']}',maxLines:2,overflow:TextOverflow.ellipsis),
                    subtitle:Text('${a['nombre_proveedor']??''} · ${moneda.format(num.tryParse('${a['precio_base']}')??0)}',maxLines:2),
                    onTap:()=>setState(()=>idProducto=_id(a['id_item'])));
                })),
              if(field.hasError)Text(field.errorText!,style:TextStyle(color:Theme.of(context).colorScheme.error,fontSize:12)),
            ])),
          const SizedBox(height:10),
          TextFormField(controller:_cantidad,keyboardType:TextInputType.number,
            decoration:const InputDecoration(labelText:'Cantidad'),
            validator:(v){final q=int.tryParse(v?.trim()??'');return q==null||q<1||q>10000?'Ingresa una cantidad entera válida.':null;}),
          if(tipo=='complementario') ...[
            const SizedBox(height:12),
            SelectorOpcionesFve(valor:costo,opciones:_costos,colores:colores,
              decoration:const InputDecoration(labelText:'Concepto'),
              onChanged:(v){if(v!=null)setState(()=>costo=v);}),
            const SizedBox(height:12),
            SelectorOpcionesFve(valor:vinculo,opciones:widget.verdes,colores:colores,
              decoration:const InputDecoration(labelText:'Activo verde al que corresponde'),
              validator:(v)=>v==null?'Vincula el costo a un activo verde elegible.':null,
              onChanged:(v)=>setState(()=>vinculo=v)),
          ],
          const SizedBox(height:12),
          TextFormField(controller:_detalle,maxLines:2,maxLength:tipo=='expansion'?300:500,
            decoration:InputDecoration(labelText:tipo=='expansion'?'Espacio de instalación':tipo=='complementario'?'Por qué es necesario para el activo verde':'Relación con el proyecto'),
            validator:(v)=>v==null||v.trim().isEmpty?'Completa este dato.':null),
          if(tipo=='expansion')Text('La tecnología se evaluará con el criterio de producto V3. No se calcularán ahorros por reemplazo.',style:TextStyle(color:Global.textSecondary,fontSize:12)),
        ])))),
      actions:[TextButton(onPressed:()=>Navigator.of(context).pop(),child:const Text('Cancelar')),
        FilledButton(onPressed:_confirmar,child:const Text('Evaluar línea'))],
    );
  }
}
