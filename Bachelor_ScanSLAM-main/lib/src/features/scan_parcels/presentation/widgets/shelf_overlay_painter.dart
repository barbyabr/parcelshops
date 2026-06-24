// lib/src/features/shelf_assign/presentation/widgets/shelf_overlay_painter.dart
import 'package:flutter/material.dart';
import '../../domain/entities.dart';

class ShelfOverlayPainter extends CustomPainter {
  final List<ShelfBand> bands;
  final String rackLetter; // e.g. 'A'
  final Rect rackCanvasRect; // where the rack is drawn inside the canvas

  ShelfOverlayPainter({
    required this.bands,
    required this.rackLetter,
    required this.rackCanvasRect,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final guide = Paint()
      ..color = const Color(0xFF1976D2)
      ..strokeWidth = 1.0;

    // draw band lines (inside rack)
    for (final b in bands) {
      final y = rackCanvasRect.top + b.vCenter * rackCanvasRect.height;
      canvas.drawLine(
        Offset(rackCanvasRect.left, y),
        Offset(rackCanvasRect.right, y),
        guide,
      );
    }

    // labels outside (left), aligned with each center
    final tp = TextPainter(textDirection: TextDirection.ltr);
    for (final b in bands) {
      final label = '$rackLetter${b.shelf}';
      tp.text = TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Colors.black87,
        ),
      );
      tp.layout(maxWidth: 80);

      final y = rackCanvasRect.top + b.vCenter * rackCanvasRect.height;
      final dx = rackCanvasRect.left - 12 - tp.width; // outside on the left
      final dy = y - tp.height / 2;
      tp.paint(canvas, Offset(dx, dy));
    }
  }

  @override
  bool shouldRepaint(covariant ShelfOverlayPainter old) =>
      old.bands != bands ||
      old.rackLetter != rackLetter ||
      old.rackCanvasRect != rackCanvasRect;
}
