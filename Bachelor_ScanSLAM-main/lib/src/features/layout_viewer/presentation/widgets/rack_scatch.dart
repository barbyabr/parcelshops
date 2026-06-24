import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';

/// Front-view rack sketch drawn to scale (width × height).
/// Shelf IDs are shown OUTSIDE the rack on the left gutter.
class SimpleRackSketch extends StatelessWidget {
  final double rackWidthM; // meters (X)
  final double rackLengthM; // meters (Y) → front view "height"
  final int shelves;
  final int columns;
  final String? rackId;
  final Size rackSize; // canvas size in px
  final bool showBoxes; // keep false for now
  final int seed;
  final double? pixelsPerMeter; // optional fixed scale
  final RackMeta? meta; // to render shelf labels

  const SimpleRackSketch({
    super.key,
    required this.rackWidthM,
    required this.rackLengthM,
    required this.shelves,
    this.columns = 1,
    this.rackId,
    this.rackSize = const Size(460, 300),
    this.showBoxes = false,
    this.seed = 1,
    this.pixelsPerMeter,
    this.meta,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      size: rackSize,
      painter: _SimpleRackPainter(
        rackWidthM: rackWidthM,
        rackHeightM: rackLengthM, // vertical edge is height
        shelves: shelves.clamp(1, 50),
        columns: columns.clamp(1, 6),
        rackId: rackId,
        showBoxes: showBoxes,
        seed: seed,
        pixelsPerMeter: pixelsPerMeter,
        meta: meta,
      ),
    );
  }
}

class _SimpleRackPainter extends CustomPainter {
  final double rackWidthM;
  final double rackHeightM;
  final int shelves;
  final int columns;
  final String? rackId;
  final bool showBoxes;
  final int seed;
  final double? pixelsPerMeter;
  final RackMeta? meta;

  _SimpleRackPainter({
    required this.rackWidthM,
    required this.rackHeightM,
    required this.shelves,
    required this.columns,
    required this.rackId,
    required this.showBoxes,
    required this.seed,
    required this.pixelsPerMeter,
    required this.meta,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // Colors & metrics
    final steel = const Color(0xFF6D7B8A);
    final steelDark = const Color(0xFF405160);
    final bg = Colors.white;

    final postWidth = 10.0;
    final shelfThickness = 6.0;
    final topPlaqueSpace = 24.0;
    final outerMargin = 14.0;

    // Left gutter for shelf labels (outside the rack)
    const gutterWidth = 46.0; // ← label area
    const gutterPadX = 8.0; // label left padding
    const tickLen = 8.0; // small tick line pointing to rack

    // Background
    canvas.drawRect(Offset.zero & size, Paint()..color = bg);

    // Compute pixels-per-meter to respect proportions
    final safeWidthM = math.max(rackWidthM, 0.01);
    final safeHeightM = math.max(rackHeightM, 0.01);
    final usableW =
        size.width -
        outerMargin * 2 -
        postWidth * 2 -
        gutterWidth; // reserve left gutter
    final usableH = size.height - outerMargin * 2 - topPlaqueSpace;

    final ppmFromW = usableW / safeWidthM;
    final ppmFromH = usableH / safeHeightM;
    final ppm = pixelsPerMeter ?? math.min(ppmFromW, ppmFromH);

    // Actual rack rect (centered, but with reserved left gutter)
    final actualRackW = safeWidthM * ppm;
    final actualRackH = safeHeightM * ppm;

    final totalW = gutterWidth + postWidth + actualRackW + postWidth;
    final totalH = topPlaqueSpace + actualRackH;

    if (totalW.isNaN || totalH.isNaN || totalW <= 0 || totalH <= 0) {
      _paintFallback(canvas, size);
      return;
    }

    final startX = (size.width - totalW) / 2.0;
    final startY = (size.height - totalH) / 2.0;

    final gutterRect = Rect.fromLTWH(
      startX, // left gutter
      startY + topPlaqueSpace,
      gutterWidth,
      actualRackH,
    );

    final rackRect = Rect.fromLTWH(
      gutterRect.right + postWidth, // rack body (between posts)
      startY + topPlaqueSpace,
      actualRackW,
      actualRackH,
    );

    if (!rackRect.isFinite || rackRect.width <= 0 || rackRect.height <= 0) {
      _paintFallback(canvas, size);
      return;
    }

    // Posts (left/right)
    final postPaint = Paint()..color = steelDark;
    // left post
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(
          rackRect.left - postWidth,
          rackRect.top,
          postWidth,
          rackRect.height,
        ),
        const Radius.circular(2),
      ),
      postPaint,
    );
    // right post
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(rackRect.right, rackRect.top, postWidth, rackRect.height),
        const Radius.circular(2),
      ),
      postPaint,
    );

    // Columns (uprights between bays)
    final bayWidth = rackRect.width / columns;
    final uprPaint = Paint()..color = steelDark.withOpacity(0.8);
    for (int c = 1; c < columns; c++) {
      final x = rackRect.left + c * bayWidth;
      canvas.drawRect(
        Rect.fromLTWH(x - 2, rackRect.top, 4, rackRect.height),
        uprPaint,
      );
    }

    // Shelves (planks)
    final shelfPaint = Paint()..color = steel;
    for (int i = 0; i <= shelves; i++) {
      final y = rackRect.top + (i * (rackRect.height / shelves));
      canvas.drawRect(
        Rect.fromLTWH(
          rackRect.left,
          y - (shelfThickness / 2),
          rackRect.width,
          shelfThickness,
        ),
        shelfPaint,
      );
    }

    // Rack plaque (ID) above the rack body
    if (rackId != null && rackId!.isNotEmpty) {
      final tp = TextPainter(
        text: TextSpan(
          text: rackId,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: Colors.black87,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout(maxWidth: size.width);
      final off = Offset(
        rackRect.center.dx - tp.width / 2,
        rackRect.top - tp.height - 8,
      );
      final pill = RRect.fromRectAndRadius(
        Rect.fromLTWH(off.dx - 8, off.dy - 4, tp.width + 16, tp.height + 8),
        const Radius.circular(8),
      );
      canvas.drawRRect(pill, Paint()..color = const Color(0xFFEEF3F6));
      tp.paint(canvas, off);
    }

    // ─────────────────────────────────────────────────────────────
    // Shelf IDs OUTSIDE (left gutter), centered on each band
    // ─────────────────────────────────────────────────────────────
    final shelfBandH = rackRect.height / shelves;
    final labelPainter = TextPainter(textDirection: TextDirection.ltr);

    for (int s = 0; s < shelves; s++) {
      final bandTop = rackRect.top + s * shelfBandH;
      final bandCenterY = bandTop + shelfBandH / 2;

      // Respect RackMeta ordering + labeling, else fallback
      final displayIndex = (meta?.topToBottom ?? true) ? s : (shelves - 1 - s);
      final label = meta != null
          ? meta!.shelfLabel(displayIndex)
          : 'S${displayIndex + 1}';

      labelPainter.text = TextSpan(
        text: label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF263238),
        ),
      );
      labelPainter.layout(maxWidth: gutterRect.width - gutterPadX * 2);

      // Draw small tick from gutter to left post
      final tickY = bandCenterY;
      final tickStart = Offset(gutterRect.right - 6, tickY);
      final tickEnd = Offset(tickStart.dx + tickLen, tickY);
      canvas.drawLine(
        tickStart,
        tickEnd,
        Paint()
          ..color = const Color(0xFF607D8B)
          ..strokeWidth = 1.2,
      );

      // Place text left-aligned in gutter
      final textX = gutterRect.left + gutterPadX;
      final textY = bandCenterY - labelPainter.height / 2;
      labelPainter.paint(canvas, Offset(textX, textY));
    }

    // (Optional) Boxes — off by default
    if (showBoxes) {
      final rnd = math.Random(seed);
      final boxStroke = Paint()
        ..color = const Color(0xFF8B6E45)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2;
      final boxBody = Paint()
        ..color = const Color(0xFFC8A777)
        ..style = PaintingStyle.fill;

      final paddingInBay = 6.0;
      for (int s = 0; s < shelves; s++) {
        final shelfTop = rackRect.top + s * shelfBandH + shelfThickness / 2;
        final shelfBottom = shelfTop + shelfBandH - shelfThickness;
        final usableHeight = (shelfBottom - shelfTop) - 6;

        for (int c = 0; c < columns; c++) {
          final bayLeft = rackRect.left + c * bayWidth + paddingInBay;
          final bayRight = rackRect.left + (c + 1) * bayWidth - paddingInBay;
          final bayWidthInner = bayRight - bayLeft;

          final count = 1 + rnd.nextInt(3);
          double xCursor = bayLeft;
          for (int b = 0; b < count; b++) {
            final remaining = bayRight - xCursor;
            if (remaining < 18) break;

            final w = math.max(
              18.0,
              math.min(
                remaining - 6,
                remaining * (0.3 + rnd.nextDouble() * 0.5),
              ),
            );
            final h = math.max(
              18.0,
              usableHeight * (0.35 + rnd.nextDouble() * 0.5),
            );

            final boxRect = Rect.fromLTWH(xCursor, shelfBottom - h, w, h);
            canvas.drawRect(boxRect, boxBody);
            canvas.drawRect(boxRect, boxStroke);

            final label = Rect.fromLTWH(
              boxRect.right - 10,
              boxRect.top + 6,
              8,
              6,
            );
            canvas.drawRect(
              label,
              Paint()..color = Colors.white.withOpacity(0.85),
            );
            canvas.drawRect(
              label,
              Paint()
                ..color = const Color(0xFF8B6E45)
                ..style = PaintingStyle.stroke
                ..strokeWidth = 0.8,
            );

            xCursor += w + 6;
          }
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _SimpleRackPainter old) =>
      old.rackWidthM != rackWidthM ||
      old.rackHeightM != rackHeightM ||
      old.shelves != shelves ||
      old.columns != columns ||
      old.rackId != rackId ||
      old.showBoxes != showBoxes ||
      old.seed != seed ||
      old.pixelsPerMeter != pixelsPerMeter ||
      old.meta != meta;

  void _paintFallback(Canvas canvas, Size size) {
    final tp = TextPainter(
      text: const TextSpan(
        text: 'Rack dimensions unavailable',
        style: TextStyle(color: Colors.black54, fontSize: 14),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: size.width - 20);
    tp.paint(
      canvas,
      Offset((size.width - tp.width) / 2, (size.height - tp.height) / 2),
    );
  }
}
