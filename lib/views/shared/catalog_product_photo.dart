import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:typed_data';

import 'package:finanzas_verdes/app/config/Global.dart';
import 'package:finanzas_verdes/services/session_http.dart' as http;
import 'package:finanzas_verdes/services/session_manager.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

int? catalogProductId(dynamic value) {
  final id = int.tryParse('$value');
  return id != null && id > 0 && id <= 2147483647 ? id : null;
}

// Bound the number of image requests even in the existing Wrap-based views.
class _PhotoQueue {
  static const _max = 4;
  static int _active = 0;
  static final _waiting = Queue<Completer<void>>();

  static Future<T> run<T>(Future<T> Function() action) async {
    if (_active >= _max) {
      final waiter = Completer<void>();
      _waiting.addLast(waiter);
      await waiter.future;
    } else {
      _active++;
    }
    try {
      return await action();
    } finally {
      if (_waiting.isNotEmpty) {
        _waiting.removeFirst().complete();
      } else {
        _active--;
      }
    }
  }
}

Future<http.Response?> _requestPhoto(int id, String suffix, int epoch,
    bool Function() alive) => _PhotoQueue.run(() async {
  await Future<void>.delayed(Duration.zero);
  final token = fvSession.token;
  if (!alive() || token == null || !fvSession.active || fvSession.locked ||
      fvSession.generation != epoch || !fvSession.checkTab(token)) return null;
  final response = await http.get(
    Uri.parse('${Global.baseUrl}catalogo/$id/fotografias$suffix'),
    headers: {'Authorization': 'Bearer $token'},
    timeout: const Duration(seconds: 20),
  );
  if (!alive() || fvSession.generation != epoch || !fvSession.active ||
      !fvSession.checkTab(fvSession.token)) return null;
  return response;
});

bool _webp(http.Response? response, int limit) {
  if (response == null || response.statusCode != 200 ||
      response.headers['content-type']?.split(';').first.trim() != 'image/webp') return false;
  final b = response.bodyBytes;
  return b.length >= 12 && b.length <= limit &&
      String.fromCharCodes(b.take(4)) == 'RIFF' &&
      String.fromCharCodes(b.skip(8).take(4)) == 'WEBP';
}

Uri? catalogPhotoSource(dynamic value) {
  final u = Uri.tryParse('${value ?? ''}');
  const hosts = {'lapipa.com', 'www.lapipa.com', 'comercialcaldas.com', 'www.comercialcaldas.com'};
  if (u == null || u.scheme != 'https' || !hosts.contains(u.host) ||
      u.userInfo.isNotEmpty || u.port != 443) return null;
  return u;
}

/// Public reference images only; do not attach API authorization or proxy them.
Uri? catalogReferenceUrl(dynamic value) {
  final uri = catalogPhotoSource(value);
  if (uri == null || !{'comercialcaldas.com','www.comercialcaldas.com'}.contains(uri.host) ||
      uri.toString().length > 2048 || uri.fragment.isNotEmpty) return null;
  final path = uri.path.toLowerCase();
  if (RegExp(r'\.(svg|gif|pdf|js|html?|css|ico)$').hasMatch(path) ||
      RegExp(r'(?:^|[/_.-])(?:logo|placeholder|no[-_]?image|sin[-_]?imagen|loading|spinner|sprite|favicon|icon|avatar|banner|default)(?:[/_.-]|$)').hasMatch(path)) return null;
  if (!RegExp(r'\.(jpe?g|png|webp|avif)$').hasMatch(path) &&
      !RegExp(r'(?:^|/)(?:images?|imagenes|fotos|storage|uploads)(?:/|$)').hasMatch(path)) return null;
  return uri;
}

class _PhotoContent {
  final Uint8List? bytes;
  final Uri? reference;
  const _PhotoContent({this.bytes, this.reference});
}

_PhotoContent? _coverContent(http.Response? r) {
  if (_webp(r, 160 * 1024)) return _PhotoContent(bytes: r!.bodyBytes);
  if (r == null || r.statusCode != 200 || r.bodyBytes.length > 16 * 1024 ||
      r.headers['content-type']?.split(';').first.trim() != 'application/json') return null;
  try {
    final data = jsonDecode(utf8.decode(r.bodyBytes));
    if (data is! Map || data['tipo'] != 'referencia') return null;
    final uri = catalogReferenceUrl(data['url_origen']);
    return uri == null ? null : _PhotoContent(reference: uri);
  } catch (_) { return null; }
}

/// Consistent, theme-aware frame; the placeholder never invents a product image.
class CatalogPhotoFrame extends StatelessWidget {
  final Uint8List? bytes;
  final bool loading;
  final bool compact;
  final Uri? reference;
  const CatalogPhotoFrame({super.key, this.bytes, this.reference, this.loading = false, this.compact = false});

  Widget _empty(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center, mainAxisSize: MainAxisSize.min,
    children: [Icon(Icons.image_not_supported_outlined,
      color: Theme.of(context).colorScheme.onSurfaceVariant, size: compact ? 17 : 30),
      if (!compact) ...[const SizedBox(height: 4), const Text('Sin imagen', style: TextStyle(fontSize: 12))]],
  );
  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(10),
    child: ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainerHighest.withOpacity(.50),
      child: Center(child: loading ? const SizedBox(width: 22, height: 22,
        child: CircularProgressIndicator(strokeWidth: 2)) : reference != null ?
        IgnorePointer(child: Image.network(reference!.toString(), width: double.infinity,
          height: double.infinity, fit: BoxFit.contain, gaplessPlayback: false,
          // A normal public HTML image on web. No bearer token, API headers,
          // local proxy, or stored binary; a provider denial remains a denial.
          webHtmlElementStrategy: WebHtmlElementStrategy.prefer,
          errorBuilder: (_, __, ___) => _empty(context))) : bytes == null ? _empty(context) :
        Image.memory(bytes!, width: double.infinity, height: double.infinity,
          fit: BoxFit.contain, gaplessPlayback: false,
          errorBuilder: (_, __, ___) => _empty(context))),
    ),
  );
}

/// Use the same product id everywhere. Only validated public references reach Image.network; never a token.
class CatalogProductPhoto extends StatelessWidget {
  final dynamic idItem;
  final String nombre;
  final double height, width;
  final Object? revision;
  const CatalogProductPhoto({super.key, required this.idItem, this.nombre = 'Producto',
    this.height = 130, this.width = double.infinity, this.revision});

  @override
  Widget build(BuildContext context) {
    final id = catalogProductId(idItem);
    return SizedBox(width: width, height: height, child: AnimatedBuilder(
      animation: fvSession,
      builder: (_, __) {
        if (id == null || !fvSession.active || fvSession.locked) {
          return CatalogPhotoFrame(compact: height < 78);
        }
        return _PhotoTile(key: ValueKey((id, fvSession.generation, revision)), id: id,
          nombre: nombre, epoch: fvSession.generation, compact: height < 78);
      },
    ));
  }
}

class _PhotoTile extends StatefulWidget {
  final int id, epoch;
  final String nombre;
  final bool compact;
  const _PhotoTile({super.key, required this.id, required this.epoch,
    required this.nombre, required this.compact});
  @override State<_PhotoTile> createState() => _PhotoTileState();
}
class _PhotoTileState extends State<_PhotoTile> {
  late Future<_PhotoContent?> _cover;
  @override void initState() {
    super.initState();
    _cover = _load();
  }
  Future<_PhotoContent?> _load() async {
    try {
      final r = await _requestPhoto(widget.id, '/portada', widget.epoch, () => mounted);
      return _coverContent(r);
    } catch (_) { return null; }
  }
  Future<void> _open() async {
    if (!mounted || !fvSession.active || fvSession.locked ||
        fvSession.generation != widget.epoch) return;
    await showDialog<void>(context: context, builder: (_) => _PhotoGallery(
      id: widget.id, nombre: widget.nombre, epoch: widget.epoch));
    if (mounted && fvSession.generation == widget.epoch) setState(() => _cover = _load());
  }
  @override Widget build(BuildContext context) => FutureBuilder<_PhotoContent?>(
    future: _cover,
    builder: (_, snap) {
      final reference = snap.data?.reference;
      final frame = CatalogPhotoFrame(bytes: snap.data?.bytes, reference: reference,
        loading: snap.connectionState != ConnectionState.done, compact: widget.compact);
      // Platform-view images can consume pointer events on web. Keep a real
      // accessible action outside their bounds for opening the existing gallery.
      if (reference != null) {
        final action = Tooltip(message: 'Ver fotografías de ${widget.nombre}',
          child: Material(color: Theme.of(context).colorScheme.surfaceContainerHighest,
            borderRadius: BorderRadius.circular(8), child: InkWell(onTap: _open,
              borderRadius: BorderRadius.circular(8), child: SizedBox(
                width: widget.compact ? 22 : double.infinity,
                height: widget.compact ? double.infinity : 26,
                child: Center(child: Icon(Icons.zoom_in, size: widget.compact ? 17 : 20))))));
        return widget.compact ? Row(children:[Expanded(child: frame), const SizedBox(width: 2), action]) :
          Column(children:[Expanded(child: frame), const SizedBox(height: 2), action]);
      }
      return Tooltip(message: 'Ver fotografías de ${widget.nombre}',
        child: Semantics(button: true, label: 'Ver fotografías de ${widget.nombre}',
          child: Material(color: Colors.transparent, child: InkWell(
            onTap: _open, borderRadius: BorderRadius.circular(10),
            child: Stack(fit: StackFit.expand, children: [frame,
              if (snap.hasData) Positioned(right: 5, bottom: 5, child: DecoratedBox(
                decoration: BoxDecoration(color: Theme.of(context).colorScheme.surface.withOpacity(.90),
                  borderRadius: BorderRadius.circular(6)),
                child: Padding(padding: const EdgeInsets.all(4),
                  child: Icon(Icons.zoom_in, size: widget.compact ? 14 : 20)))),
            ]),
          )),
        ));
    },
  );
}

class _PhotoGallery extends StatefulWidget {
  final int id, epoch;
  final String nombre;
  const _PhotoGallery({required this.id, required this.epoch, required this.nombre});
  @override State<_PhotoGallery> createState() => _PhotoGalleryState();
}
class _PhotoGalleryState extends State<_PhotoGallery> {
  late Future<Map<String, dynamic>?> _info;
  Future<Uint8List?>? _image;
  int _index = 0;
  String? _imageKey;
  @override void initState() {super.initState();_info = _loadInfo();}
  bool get _available => mounted && fvSession.active && !fvSession.locked && fvSession.generation == widget.epoch;
  Future<Map<String, dynamic>?> _loadInfo() async {
    try {
      final r = await _requestPhoto(widget.id, '', widget.epoch, () => mounted);
      if (r == null || r.statusCode != 200 || r.bodyBytes.length > 256 * 1024) return null;
      final parsed = jsonDecode(utf8.decode(r.bodyBytes));
      return parsed is Map ? Map<String,dynamic>.from(parsed) : null;
    } catch (_) { return null; }
  }
  Future<Uint8List?> _load(Map foto) async {
    final tipo = foto['tipo']; final id = catalogProductId(foto['id']);
    if (id == null || !['manual','externa'].contains(tipo) || (tipo == 'externa' && id > 4)) return null;
    try {
      final r = await _requestPhoto(widget.id, '/$tipo/$id', widget.epoch, () => mounted);
      return _webp(r, 1024 * 1024) ? r!.bodyBytes : null;
    } catch (_) {return null;}
  }
  void _retry() => setState(() {_index=0;_imageKey=null;_image=null;_info=_loadInfo();});
  Future<void> _openSource(Uri uri) async {
    try {if (await launchUrl(uri, mode: LaunchMode.externalApplication)) return;} catch (_) {}
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('No se pudo abrir el enlace de origen.')));
  }
  Widget _content(BuildContext context) => FutureBuilder<Map<String,dynamic>?>(
    future: _info, builder: (_, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) return const Center(child: CircularProgressIndicator());
      final data = snapshot.data;
      if (data == null) return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Text('No fue posible consultar las fotografías.'),
        TextButton(onPressed: _retry, child: const Text('Reintentar'))]);
      final raw = data['fotografias'];
      final fotos = raw is List ? raw.whereType<Map>().where((f)=>catalogProductId(f['id']) != null && (['manual','externa'].contains(f['tipo']) || (f['tipo']=='referencia' && catalogReferenceUrl(f['url_origen'])!=null))).toList() : <Map>[];
      final source = catalogPhotoSource(data['url_producto']);
      if (fotos.isEmpty) return Column(mainAxisAlignment: MainAxisAlignment.center, children: [
        const Icon(Icons.image_not_supported_outlined,size:40), const SizedBox(height:8),
        const Text('Sin imágenes disponibles'),
        if (source != null) TextButton.icon(onPressed:()=>_openSource(source),
          icon:const Icon(Icons.open_in_new,size:17), label:const Text('Ver producto original')),
        TextButton(onPressed:_retry,child:const Text('Actualizar'))]);
      final current = _index.clamp(0, fotos.length - 1).toInt();
      final foto = fotos[current]; final key = '${foto['tipo']}/${foto['id']}';
      final reference = foto['tipo']=='referencia' ? catalogReferenceUrl(foto['url_origen']) : null;
      if (_imageKey != key) {_imageKey=key;_image=reference==null?_load(foto):null;}
      final photoSource = catalogPhotoSource(foto['url_origen']);
      return Column(children: [
        Expanded(child: reference != null ? CatalogPhotoFrame(reference: reference) : FutureBuilder<Uint8List?>(future: _image,builder: (_, image) => InteractiveViewer(
          key: ValueKey(key), minScale: 1,maxScale: 4,
          child: SizedBox.expand(child: CatalogPhotoFrame(bytes: image.data,
            loading: image.connectionState != ConnectionState.done)),
        ))),
        const SizedBox(height:8),
        Row(mainAxisAlignment:MainAxisAlignment.center,children:[
          IconButton(tooltip:'Foto anterior',onPressed:current>0?()=>setState(()=>_index=current-1):null,icon:const Icon(Icons.chevron_left)),
          Flexible(child: Text('${current+1} / ${fotos.length} · ${foto['tipo']=='manual'?'Foto del proveedor':foto['tipo']=='referencia'?'Imagen de referencia':'Foto de catálogo'}',textAlign:TextAlign.center)),
          IconButton(tooltip:'Foto siguiente',onPressed:current+1<fotos.length?()=>setState(()=>_index=current+1):null,icon:const Icon(Icons.chevron_right)),
        ]),
        if (reference != null) TextButton.icon(onPressed:()=>_openSource(reference), icon:const Icon(Icons.open_in_new,size:17),label:const Text('Abrir imagen original en tamaño completo')),
        if (photoSource != null || source != null) Wrap(alignment:WrapAlignment.center,children:[
          if (photoSource != null && reference == null) TextButton.icon(onPressed:()=>_openSource(photoSource),icon:const Icon(Icons.open_in_new,size:15),label:const Text('URL de imagen')),
          if (source != null) TextButton.icon(onPressed:()=>_openSource(source),icon:const Icon(Icons.storefront_outlined,size:15),label:const Text('Producto original')),
        ]),
        Text('Imagen de referencia · ${data['proveedor'] ?? 'Proveedor'}',textAlign:TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall),
      ]);
    },
  );
  @override Widget build(BuildContext context) => Dialog(
    insetPadding: const EdgeInsets.all(14),
    child: ConstrainedBox(constraints:const BoxConstraints(maxWidth:720),child: SizedBox(
      height: MediaQuery.sizeOf(context).height * .78,
      child: Padding(padding:const EdgeInsets.all(16),child: Column(children:[
        Row(children:[Expanded(child:Text(widget.nombre,maxLines:2,overflow:TextOverflow.ellipsis,
          style:Theme.of(context).textTheme.titleMedium)),IconButton(tooltip:'Cerrar fotografías',onPressed:()=>Navigator.of(context).pop(),icon:const Icon(Icons.close))]),
        const SizedBox(height:10),
        Expanded(child:AnimatedBuilder(animation:fvSession,builder:(_,__)=>_available?_content(context):const Center(child:Text('Valida tu sesión para consultar las fotografías.')))),
      ])),
    )),
  );
}
