import 'package:finanzas_verdes/views/shared/catalog_product_photo.dart';
import 'package:finanzas_verdes/services/session_manager.dart';
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:url_launcher/url_launcher.dart';

class DetalleProductoAdmin extends StatefulWidget {
  const DetalleProductoAdmin({
    super.key,
    required this.producto,
    required this.fondo,
    required this.acento,
    required this.cargarDetalle,
    required this.cargarImagen,
  });

  final Map<String, dynamic> producto;
  final Color fondo;
  final Color acento;
  final Future<Map<String, dynamic>> Function(int) cargarDetalle;
  final Future<Uint8List> Function(int, int) cargarImagen;

  @override
  State<DetalleProductoAdmin> createState() => _DetalleProductoAdminState();
}

class _DetalleProductoAdminState extends State<DetalleProductoAdmin> {
  late final int? _id = int.tryParse('${widget.producto['id_item']}');
  late Future<Map<String, dynamic>> _detalle;

  @override
  void initState() {
    super.initState();
    _detalle = _consultar();
  }

  Future<Map<String, dynamic>> _consultar() async {
    final id = _id;
    if (id == null || id <= 0) throw StateError('Producto sin identificador');
    return widget.cargarDetalle(id);
  }

  String _valor(dynamic valor) {
    if (valor == null) return 'No registrado';
    if (valor is bool) return valor ? 'Sí' : 'No';
    if (valor is Map || valor is List) {
      if ((valor is Map && valor.isEmpty) || (valor is List && valor.isEmpty)) {
        return 'No registrado';
      }
      return const JsonEncoder.withIndent('  ').convert(valor);
    }
    final texto = valor.toString().trim();
    return texto.isEmpty ? 'No registrado' : texto;
  }

  String _precio(dynamic valor) {
    final numero = num.tryParse('${valor ?? ''}');
    if (numero == null || !numero.isFinite || numero < 0) return 'No registrado';
    return NumberFormat.currency(locale: 'es_CO', symbol: '\$', decimalDigits: 0).format(numero);
  }

  String _fecha(dynamic valor) {
    if (valor == null) return 'No registrada';
    final fecha = DateTime.tryParse(valor.toString());
    return fecha == null ? _valor(valor) : DateFormat('dd/MM/yyyy · HH:mm').format(fecha.toLocal());
  }

  Uri? _origen(dynamic valor) {
    final uri = Uri.tryParse('${valor ?? ''}'.trim());
    if (uri == null || !['http', 'https'].contains(uri.scheme) ||
        uri.host.isEmpty || uri.userInfo.isNotEmpty) return null;
    return uri;
  }

  Future<void> _abrir(Uri uri) async {
    try {
      if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;
    } catch (_) {
      // El enlace queda visible para copiarlo aunque no se pueda abrir.
    }
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      const SnackBar(content: Text('No se pudo abrir el enlace original.')),
    );
  }

  Widget _titulo(String texto) => Padding(
    padding: const EdgeInsets.only(top: 18, bottom: 8),
    child: Text(texto, style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700, color: widget.acento)),
  );

  Widget _campo(String etiqueta, String valor) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(etiqueta, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
        const SizedBox(height: 3),
        SelectableText(valor),
      ],
    ),
  );

  List<Widget> _especificaciones(dynamic valor) {
    dynamic datos = valor;
    if (datos is String) {
      try { datos = jsonDecode(datos); } catch (_) { /* conservar texto original */ }
    }
    if (datos is Map && datos.isNotEmpty) {
      return datos.entries.map<Widget>((e) => _campo(
        e.key.toString().replaceAll('_', ' '), _valor(e.value),
      )).toList();
    }
    if (datos == null || (datos is Map && datos.isEmpty) ||
        (datos is List && datos.isEmpty) || (datos is String && datos.trim().isEmpty)) {
      return [const Text('No hay especificaciones técnicas registradas.')];
    }
    return [SelectableText(_valor(datos))];
  }

  Widget _imagenes(Map<String, dynamic> p, bool consultado) {
    if (!consultado) return const Text('Imágenes pendientes de consulta.');
    final raw = p['imagenes'];
    final imagenes = raw is List ? raw.whereType<Map>().toList() : <Map>[];
    if (imagenes.isEmpty) return const Text('No hay imágenes asociadas.');
    final id = _id;
    if (id == null) return const Text('Imágenes no disponibles.');
    return LayoutBuilder(builder: (context, constraints) {
      final ancho = constraints.maxWidth >= 440 ? (constraints.maxWidth - 12) / 2 : constraints.maxWidth;
      final tarjetas = <Widget>[];
      for (final imagen in imagenes) {
        final idArchivo = int.tryParse('${imagen['id_archivo']}');
        if (idArchivo == null || idArchivo <= 0) continue;
        tarjetas.add(SizedBox(width: ancho, child: _ImagenDetalleProducto(
          key: ValueKey('$id/$idArchivo'),
          nombre: _valor(imagen['nombre_original']),
          fondo: widget.fondo,
          cargar: () => widget.cargarImagen(id, idArchivo),
        )));
      }
      if (tarjetas.isEmpty) return const Text('Imágenes no disponibles.');
      return Wrap(spacing: 12, runSpacing: 12, children: tarjetas);
    });
  }

  Widget _contenido(Map<String, dynamic> p, AsyncSnapshot<Map<String, dynamic>> snapshot) {
    final origen = _origen(p['url_origen']);
    final tieneOrigen = '${p['url_origen'] ?? ''}'.trim().isNotEmpty;
    final disponibilidad = p['disponible'];
    final consultado = snapshot.connectionState == ConnectionState.done && snapshot.hasData && !snapshot.hasError;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (snapshot.connectionState != ConnectionState.done) ...[
        const LinearProgressIndicator(),
        const SizedBox(height: 8),
        const Text('Consultando detalle e imágenes…'),
        const SizedBox(height: 12),
      ] else if (snapshot.hasError) ...[
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(border: Border.all(color: Colors.orange), borderRadius: BorderRadius.circular(10)),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('No se pudo consultar el detalle. Se muestra la información del listado.'),
            TextButton(
              onPressed: () {
                setState(() {
                  _detalle = _consultar();
                });
              },
              child: const Text('Reintentar'),
            ),
          ]),
        ),
        const SizedBox(height: 12),
      ],
      SelectableText(_valor(p['nombre']), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
      const SizedBox(height: 4),
      SelectableText(_valor(p['nombre_proveedor'])),
      const SizedBox(height: 12),
      Wrap(spacing: 8, runSpacing: 6, children: [
        Chip(label: Text(disponibilidad == true ? 'Disponible' : disponibilidad == false ? 'No disponible' : 'Disponibilidad no registrada')),
        Chip(label: Text(_valor(p['categoria_taxonomia'] ?? widget.producto['categoria_taxonomia'] ?? 'Fuera del piloto'))),
        if ((p['categoria_taxonomia'] ?? widget.producto['categoria_taxonomia']) == 'Neveras y refrigeración')
          Chip(label: Text(_valor(p['subtipo_refrigeracion'] ?? widget.producto['subtipo_refrigeracion'] ?? 'Clasificación pendiente'))),
        Chip(label: Text(tieneOrigen ? 'Crawler' : 'Manual')),
      ]),
      const SizedBox(height: 12),
      Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(color: widget.acento.withOpacity(.08), borderRadius: BorderRadius.circular(12)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text('Precio registrado (COP)'),
          SelectableText(_precio(p['precio_base']), style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700, color: widget.acento)),
        ]),
      ),
      _titulo('Descripción del producto'),
      SelectableText(_valor(p['descripcion'])),
      _titulo('Especificaciones técnicas'),
      ..._especificaciones(p['especificaciones']),
      _titulo('Imágenes'),
      if (consultado && _id != null && fvSession.active) ...[
        CatalogProductPhoto(idItem: _id, nombre: _valor(p['nombre']), height: 200),
        const SizedBox(height: 8),
      ],
      if (consultado && fvSession.active) ...[
        if (p['imagenes'] is List && (p['imagenes'] as List).isNotEmpty) ...[
          _titulo('Imágenes cargadas manualmente'),
          _imagenes(p, consultado),
        ],
      ] else _imagenes(p, consultado),
      _titulo('Información del registro'),
      _campo('Identificador del producto', _valor(p['id_item'])),
      _campo('Proveedor', _valor(p['nombre_proveedor'])),
      _campo('Identificador del proveedor', _valor(p['id_proveedor'])),
      _campo('Estado del registro', _valor(p['estado'])),
      _campo('Fecha de creación', _fecha(p['created_at'])),
      _campo('Última actualización', _fecha(p['updated_at'])),
      _campo('Origen', tieneOrigen ? 'Fuente externa (crawler)' : 'Registro manual'),
      if (tieneOrigen) _campo('Enlace original', _valor(p['url_origen'])),
      if (origen != null) OutlinedButton.icon(
        onPressed: () => _abrir(origen),
        icon: const Icon(Icons.open_in_new, size: 18),
        label: const Text('Ver producto original'),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: widget.fondo,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 20),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: 760, maxHeight: MediaQuery.sizeOf(context).height * .88),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 10, 8, 10),
            child: Row(children: [
              Icon(Icons.inventory_2_outlined, color: widget.acento),
              const SizedBox(width: 10),
              const Expanded(child: Text('Detalle del producto', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700))),
              IconButton(tooltip: 'Cerrar detalle', onPressed: () => Navigator.of(context).pop(), icon: const Icon(Icons.close)),
            ]),
          ),
          const Divider(height: 1),
          Flexible(child: FutureBuilder<Map<String, dynamic>>(
            future: _detalle,
            builder: (context, snapshot) {
              final p = snapshot.hasData && !snapshot.hasError && snapshot.connectionState == ConnectionState.done
                  ? snapshot.data! : widget.producto;
              return SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(18, 16, 18, 20),
                child: SizedBox(width: double.infinity, child: _contenido(p, snapshot)),
              );
            },
          )),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Align(alignment: Alignment.centerRight, child: TextButton(
              onPressed: () => Navigator.of(context).pop(), child: const Text('Cerrar'),
            )),
          ),
        ]),
      ),
    );
  }
}

class _ImagenDetalleProducto extends StatefulWidget {
  const _ImagenDetalleProducto({super.key, required this.nombre, required this.fondo, required this.cargar});
  final String nombre;
  final Color fondo;
  final Future<Uint8List> Function() cargar;
  @override
  State<_ImagenDetalleProducto> createState() => _ImagenDetalleProductoState();
}

class _ImagenDetalleProductoState extends State<_ImagenDetalleProducto> {
  bool _cargando = true;
  Uint8List? _bytes;

  @override
  void initState() {
    super.initState();
    unawaited(_solicitarImagen());
  }

  Future<void> _solicitarImagen() async {
    Uint8List? bytes;
    try {
      final respuesta = await widget.cargar();
      if (respuesta.isNotEmpty) bytes = respuesta;
    } catch (_) {
      // Una solicitud fallida no debe escapar al framework ni al modal.
    }
    if (!mounted) return;
    setState(() {
      _bytes = bytes;
      _cargando = false;
    });
  }

  void _reintentar() {
    if (_cargando) return;
    setState(() {
      _bytes = null;
      _cargando = true;
    });
    unawaited(_solicitarImagen());
  }

  Widget _botonReintentar() => Center(child: TextButton.icon(
    key: const ValueKey('detalle-producto-reintentar-imagen'),
    onPressed: _reintentar,
    icon: const Icon(Icons.broken_image_outlined),
    label: const Text('Reintentar imagen'),
  ));

  Widget _vistaImagen() {
    if (_cargando) return const Center(child: CircularProgressIndicator());
    final bytes = _bytes;
    if (bytes == null) return _botonReintentar();
    return InkWell(
      onTap: () => showDialog<void>(context: context, builder: (context) => Dialog(
        backgroundColor: widget.fondo, surfaceTintColor: Colors.transparent,
        child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 860), child: Column(mainAxisSize: MainAxisSize.min, children: [
          Align(alignment: Alignment.centerRight, child: IconButton(tooltip: 'Cerrar imagen', icon: const Icon(Icons.close), onPressed: () => Navigator.of(context).pop())),
          Flexible(child: InteractiveViewer(child: Image.memory(bytes, fit: BoxFit.contain,
            errorBuilder: (_, __, ___) => const Center(child: Text('Imagen no disponible'))))),
        ])),
      )),
      child: Image.memory(bytes, fit: BoxFit.contain,
        errorBuilder: (_, __, ___) => _botonReintentar()),
    );
  }

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
    ClipRRect(borderRadius: BorderRadius.circular(10), child: AspectRatio(aspectRatio: 4 / 3,
      child: _vistaImagen(),
    )),
    const SizedBox(height: 4),
    Text(widget.nombre, maxLines: 2, overflow: TextOverflow.ellipsis),
  ]);
}
