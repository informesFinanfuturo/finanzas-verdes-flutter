import 'package:flutter/material.dart';
import 'package:pdf/widgets.dart' as pdf;

// QR is rendered locally from the barcode generator already exported by pdf.
// A white quiet zone is reserved around the symbol; no network service is used.
class MfaQrPainter extends CustomPainter {
  final String value;
  const MfaQrPainter(this.value);
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Colors.white);
    final extent = size.shortestSide * 0.80;
    final shift = (size.shortestSide - extent) / 2;
    final bars = pdf.Barcode.qrCode().make(value, width: extent, height: extent, drawText: false);
    final black = Paint()..color = Colors.black..isAntiAlias = false;
    for (final bar in bars.whereType<pdf.BarcodeBar>()) {
      if (bar.black) canvas.drawRect(Rect.fromLTWH(shift + bar.left, shift + bar.top, bar.width, bar.height), black);
    }
  }
  @override
  bool shouldRepaint(covariant MfaQrPainter oldDelegate) => oldDelegate.value != value;
}
