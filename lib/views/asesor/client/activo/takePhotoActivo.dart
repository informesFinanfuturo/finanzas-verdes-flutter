import 'dart:io';
import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

class Takephotoactivo extends StatefulWidget {
  const Takephotoactivo({super.key});

  @override
  State<Takephotoactivo> createState() => _TakephotoactivoState();
}

class _TakephotoactivoState extends State<Takephotoactivo> {
  CameraController? controller;
  bool takingPhoto = false;
  bool switchingCamera = false;
  List<CameraDescription> cameras = [];
  final List<XFile> photos = [];
  double zoom = 1.0;
  double minZoom = 1.0;
  double maxZoom = 1.0;

  static const double overlayWidth = 350;
  static const double overlayHeight = 550;
  static const double overlayRadius = 12;

  @override
  void initState() {
    super.initState();
    initCamera();
  }

  Future<void> initCamera() async {
    try {
      cameras = await availableCameras();
      if (cameras.isEmpty) throw StateError('No se encontró una cámara');
      final back = cameras.where((c) => c.lensDirection == CameraLensDirection.back);
      await _activate(back.isNotEmpty ? back.first : cameras.first);
    } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('No fue posible iniciar la cámara: $e')));
    }
  }

  Future<void> _activate(CameraDescription camera) async {
    final old = controller;
    final next = CameraController(camera, ResolutionPreset.high, enableAudio: false);
    if (mounted) setState(() { switchingCamera = true; controller = null; });
    await old?.dispose();
    try {
      await next.initialize();
      minZoom = await next.getMinZoomLevel();
      maxZoom = await next.getMaxZoomLevel();
      zoom = minZoom;
      if (!mounted) { await next.dispose(); return; }
      setState(() { controller = next; switchingCamera = false; });
    } catch (_) {
      await next.dispose();
      if (mounted) setState(() => switchingCamera = false);
      rethrow;
    }
  }

  Future<void> _switchCamera() async {
    if (takingPhoto || switchingCamera || cameras.length < 2) return;
    final current = controller?.description;
    final options = cameras.where((c) => c.lensDirection != current?.lensDirection);
    final next = options.isNotEmpty ? options.first : cameras.firstWhere(
      (c) => c.name != current?.name, orElse: () => cameras.first);
    try { await _activate(next); } catch (e) {
      if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    }
  }

  Future<void> _setZoom(double value) async {
    if (controller?.value.isInitialized != true) return;
    final bounded = value.clamp(minZoom, maxZoom).toDouble();
    await controller!.setZoomLevel(bounded);
    if (mounted) setState(() => zoom = bounded);
  }

  /// ✅ toma foto y devuelve SOLO lo del recuadro
  Future<void> _takeAndCrop() async {
    if (controller == null || !controller!.value.isInitialized || takingPhoto) {
      return;
    }

    try {
      setState(() => takingPhoto = true);

      final XFile originalFile = await controller!.takePicture();

      final croppedFile = await _cropToOverlay(originalFile);

      if (!mounted) return;
      setState(() => photos.add(croppedFile));
    } catch (e) {
      if (!mounted) return;

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Error tomando foto: $e')),
      );
    } finally {
      if (mounted) setState(() => takingPhoto = false);
    }
  }

  Future<XFile> _cropToOverlay(XFile originalFile) async {
    final fileBytes = await File(originalFile.path).readAsBytes();
    final decoded = img.decodeImage(fileBytes);

    if (decoded == null) {
      throw Exception('No se pudo decodificar la imagen');
    }

    // ✅ tamaño real de la pantalla actual
    final screenSize = MediaQuery.of(context).size;

    // ✅ tamaño "source" usado por CameraPreview en tu FittedBox
    // OJO: como haces swap en el preview:
    // width = previewSize.height
    // height = previewSize.width
    final previewSize = controller!.value.previewSize!;
    final sourceW = previewSize.height;
    final sourceH = previewSize.width;

    // ✅ escala BoxFit.cover
    final scale = _coverScale(
      srcW: sourceW,
      srcH: sourceH,
      dstW: screenSize.width,
      dstH: screenSize.height,
    );

    final displayedW = sourceW * scale;
    final displayedH = sourceH * scale;

    // ✅ cuánto se recorta visualmente por cover
    final cropOffsetX = (displayedW - screenSize.width) / 2;
    final cropOffsetY = (displayedH - screenSize.height) / 2;

    // ✅ rect del overlay en coordenadas de pantalla
    final overlayLeft = (screenSize.width - overlayWidth) / 2;
    final overlayTop = (screenSize.height - overlayHeight) / 2;

    // ✅ convertir overlay pantalla -> coordenadas de "source preview"
    final previewRectLeft = (overlayLeft + cropOffsetX) / scale;
    final previewRectTop = (overlayTop + cropOffsetY) / scale;
    final previewRectWidth = overlayWidth / scale;
    final previewRectHeight = overlayHeight / scale;

    // ✅ mapear source preview -> imagen real capturada
    final ratioX = decoded.width / sourceW;
    final ratioY = decoded.height / sourceH;

    int x = (previewRectLeft * ratioX).round();
    int y = (previewRectTop * ratioY).round();
    int w = (previewRectWidth * ratioX).round();
    int h = (previewRectHeight * ratioY).round();

    // ✅ clamp de seguridad
    x = x.clamp(0, decoded.width - 1);
    y = y.clamp(0, decoded.height - 1);
    w = w.clamp(1, decoded.width - x);
    h = h.clamp(1, decoded.height - y);

    final cropped = img.copyCrop(
      decoded,
      x: x,
      y: y,
      width: w,
      height: h,
    );

    final croppedPath = p.join(
      p.dirname(originalFile.path),
      '${p.basenameWithoutExtension(originalFile.path)}_cropped.jpg',
    );

    await File(croppedPath).writeAsBytes(
      img.encodeJpg(cropped, quality: 95),
    );

    return XFile(croppedPath);
  }

  double _coverScale({
    required double srcW,
    required double srcH,
    required double dstW,
    required double dstH,
  }) {
    final scaleX = dstW / srcW;
    final scaleY = dstH / srcH;
    return scaleX > scaleY ? scaleX : scaleY;
  }

  @override
  Widget build(BuildContext context) {
    if (controller == null || !controller!.value.isInitialized) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      body: Stack(
        children: [
          SizedBox.expand(
            child: FittedBox(
              fit: BoxFit.cover,
              child: SizedBox(
                width: controller!.value.previewSize!.height,
                height: controller!.value.previewSize!.width,
                child: CameraPreview(controller!),
              ),
            ),
          ),

          const OverlayCamera(
            overlayWidth: overlayWidth,
            overlayHeight: overlayHeight,
            radius: overlayRadius,
          ),

          Positioned(
            top: 80,
            left: 20,
            right: 20,
            child: Text(
              "Ubica el activo o etiqueta dentro del recuadro\nEvita sombras",
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),

          Positioned(
            top: 125,
            left: 16,
            right: 16,
            child: SafeArea(child: Row(children: [
              IconButton(onPressed: () => Navigator.pop(context, List<XFile>.from(photos)),
                icon: const Icon(Icons.close, color: Colors.white)),
              Expanded(child: maxZoom > minZoom ? Slider(
                value: zoom.clamp(minZoom, maxZoom).toDouble(), min: minZoom, max: maxZoom,
                onChanged: takingPhoto ? null : (v) { _setZoom(v); },
              ) : const SizedBox.shrink()),
              Text('${zoom.toStringAsFixed(1)}x', style: const TextStyle(color: Colors.white)),
              IconButton(onPressed: cameras.length < 2 ? null : _switchCamera,
                icon: const Icon(Icons.cameraswitch, color: Colors.white)),
            ])),
          ),
          Positioned(bottom: 98, left: 16, right: 16,
            child: SafeArea(child: Row(children: [
              Expanded(child: Text('${photos.length} fotos', style: const TextStyle(color: Colors.white))),
              if (photos.isNotEmpty) TextButton.icon(
                onPressed: () => setState(() => photos.removeLast()),
                icon: const Icon(Icons.undo, color: Colors.white),
                label: const Text('Deshacer', style: TextStyle(color: Colors.white))),
              if (photos.isNotEmpty) FilledButton(
                onPressed: () => Navigator.pop(context, List<XFile>.from(photos)),
                child: const Text('Usar fotos')),
            ]))),
          Positioned(
            bottom: 10,
            left: 0,
            right: 0,
            child: SafeArea(
              child: Center(
                child: FloatingActionButton(
                  onPressed: takingPhoto ? null : _takeAndCrop,
                  child: takingPhoto
                      ? const CircularProgressIndicator(color: Colors.white)
                      : const Icon(Icons.camera),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    controller?.dispose();
    super.dispose();
  }
}

class OverlayCamera extends StatelessWidget {
  final double overlayWidth;
  final double overlayHeight;
  final double radius;

  const OverlayCamera({
    super.key,
    required this.overlayWidth,
    required this.overlayHeight,
    required this.radius,
  });

  @override
  Widget build(BuildContext context) {
    return ClipPath(
      clipper: HoleClipper(
        overlayWidth: overlayWidth,
        overlayHeight: overlayHeight,
        radius: radius,
      ),
      child: Container(
        color: Colors.black.withOpacity(0.6),
      ),
    );
  }
}

class HoleClipper extends CustomClipper<Path> {
  final double overlayWidth;
  final double overlayHeight;
  final double radius;

  HoleClipper({
    required this.overlayWidth,
    required this.overlayHeight,
    required this.radius,
  });

  @override
  Path getClip(Size size) {
    final path = Path()
      ..addRect(Rect.fromLTWH(0, 0, size.width, size.height));

    final hole = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(size.width / 2, size.height / 2),
            width: overlayWidth,
            height: overlayHeight,
          ),
          Radius.circular(radius),
        ),
      );

    return Path.combine(PathOperation.difference, path, hole);
  }

  @override
  bool shouldReclip(CustomClipper<Path> oldClipper) => false;
}
