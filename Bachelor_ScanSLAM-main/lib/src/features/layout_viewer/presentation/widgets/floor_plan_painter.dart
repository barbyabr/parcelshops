// features/layout_viewer/presentation/widgets/floor_plan_painter.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/room_shell_models.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';

class FloorPlanPainter extends CustomPainter {
  final List<ScannedObject> objects;
  final List<WallSegment> walls;
  final List<FloorPolygon> floors;
  final Map<String, RackMeta> rackMetas;
  final double pixelsPerMeter;
  final double minX, minZ;
  final Size canvasSize;
  final bool mirrorX;
  final bool mirrorZ;
  final bool showFakeWalls;
  final double wallThicknessPx;
  final double wallPaddingPx;
  final Color backgroundColor;
  final Map<String, List<XZPoint>> objectFootprints;

  final String? selectedObjectId;
  final Color selectedFillColor;
  final Color selectedStrokeColor;
  final double selectedStrokeWidth;

  final String? splitTargetObjectId;
  final double? splitLocalZ;

  const FloorPlanPainter({
    required this.objects,
    required this.rackMetas,
    required this.pixelsPerMeter,
    required this.minX,
    required this.minZ,
    required this.canvasSize,
    required this.mirrorX,
    required this.mirrorZ,
    required this.showFakeWalls,
    required this.wallThicknessPx,
    required this.wallPaddingPx,
    required this.backgroundColor,
    this.objectFootprints = const {},
    required this.selectedObjectId,
    required this.selectedFillColor,
    required this.selectedStrokeColor,
    required this.selectedStrokeWidth,
    required this.splitTargetObjectId,
    required this.splitLocalZ,
    required this.walls,
    required this.floors,
  });

  double _toCanvasX(double worldX) {
    final nx = (worldX - minX) * pixelsPerMeter;
    return mirrorX ? canvasSize.width - nx : nx;
  }

  double _toCanvasY(double worldZ) {
    final ny = (worldZ - minZ) * pixelsPerMeter;
    return mirrorZ ? canvasSize.height - ny : ny;
  }

  @override
  void paint(Canvas canvas, Size size) {
    // background
    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);

    // floor polygons first
    if (floors.isNotEmpty) {
      final floorFill = Paint()
        ..color = const Color(0xFFE6E6E6)
        ..style = PaintingStyle.fill;
      final floorStroke = Paint()
        ..color = const Color(0xFFBDBDBD)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.0;
      for (final poly in floors) {
        final path = _buildFloorPath(poly.points);
        if (path == null) continue;
        canvas.drawPath(path, floorFill);
        canvas.drawPath(path, floorStroke);
      }
    }

    // fake walls via convex hull
    if (showFakeWalls && objects.isNotEmpty && walls.isEmpty) {
      var hull = _computeHullCanvasCorners();
      if (hull.length >= 3) {
        if (wallPaddingPx.abs() > 0.01) {
          hull = _expandPolygonFromCentroid(hull, wallPaddingPx);
        }
        final path = Path()..addPolygon(hull, true);
        final wall = Paint()
          ..color = const Color(0xFF222222)
          ..style = PaintingStyle.stroke
          ..strokeWidth = wallThicknessPx
          ..strokeJoin = StrokeJoin.miter;
        canvas.drawPath(path, wall);
      }
    } else if (walls.isNotEmpty) {
      final wallPaint = Paint()
        ..color = const Color(0xFF222222)
        ..style = PaintingStyle.stroke
        ..strokeWidth = wallThicknessPx
        ..strokeCap = StrokeCap.round;
      for (final wall in walls) {
        final p1 = Offset(_toCanvasX(wall.start.x), _toCanvasY(wall.start.z));
        final p2 = Offset(_toCanvasX(wall.end.x), _toCanvasY(wall.end.z));
        canvas.drawLine(p1, p2, wallPaint);
      }
    }

    for (final o in objects) {
      final footprintWorld =
          objectFootprints[o.id]?.map((p) => Offset(p.x, p.z)).toList() ??
          _objectFootprintWorld(o);
      if (footprintWorld.isEmpty) continue;
      final footprintCanvas = footprintWorld
          .map((p) => Offset(_toCanvasX(p.dx), _toCanvasY(p.dy)))
          .toList();

      final isSelected = (o.id == selectedObjectId);

      final fill = Paint()
        ..color = isSelected
            ? selectedFillColor
            : const Color(0xFF333333).withOpacity(0.18);
      final stroke = Paint()
        ..color = isSelected ? selectedStrokeColor : const Color(0xFF333333)
        ..style = PaintingStyle.stroke
        ..strokeWidth = isSelected ? selectedStrokeWidth : 2.0;

      final path = Path()..addPolygon(footprintCanvas, true);
      canvas.drawPath(path, fill);
      canvas.drawPath(path, stroke);

      // shelves + labels + rack plaque
      // Use local space to align bands with object rotation if we still need it.
      final cx = footprintCanvas.map((p) => p.dx).reduce((a, b) => a + b) /
          footprintCanvas.length;
      final cy = footprintCanvas.map((p) => p.dy).reduce((a, b) => a + b) /
          footprintCanvas.length;

      canvas.save();
      canvas.translate(cx, cy);

      // Derive angle from object transform (fallback 0).
      double angle = -_yawFromMatrix(o.transformMatrix);
      final oddMirror = (mirrorX ? 1 : 0) ^ (mirrorZ ? 1 : 0);
      if (oddMirror == 1) angle = -angle;
      canvas.rotate(angle);

      final w = o.dimensions.width * pixelsPerMeter;
      final l = o.dimensions.length * pixelsPerMeter;
      final rect = Rect.fromCenter(center: Offset.zero, width: w, height: l);

      // shelves + labels + rack plaque
      final meta = rackMetas[o.id];
      if (meta != null && meta.shelves >= 1) {
        final bandH = l / meta.shelves;
        final linePaint = Paint()
          ..color = const Color(0xFF666666)
          ..strokeWidth = 1.0;

        for (int i = 1; i < meta.shelves; i++) {
          final y = rect.top + i * bandH;
          canvas.drawLine(
            Offset(rect.left, y),
            Offset(rect.right, y),
            linePaint,
          );
        }

        // shelf labels
        final tp = TextPainter(textDirection: TextDirection.ltr);
        for (int i = 0; i < meta.shelves; i++) {
          final bandCenterY = rect.top + i * bandH + bandH / 2;
          final idx = meta.topToBottom ? i : (meta.shelves - 1 - i);
          final label = meta.shelfLabel(idx);
          tp.text = TextSpan(
            text: label,
            style: const TextStyle(fontSize: 10, color: Color(0xFF333333)),
          );
          tp.layout();
          tp.paint(canvas, Offset(-tp.width / 2, bandCenterY - tp.height / 2));
        }

        // rack ID plaque
        if (meta.rackId.isNotEmpty) {
          final rackTp = TextPainter(
            text: TextSpan(
              text: meta.rackId,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.black,
              ),
            ),
            textDirection: TextDirection.ltr,
          )..layout(maxWidth: w);
          final off = Offset(-rackTp.width / 2, rect.top - rackTp.height - 2);
          final pill = RRect.fromRectAndRadius(
            Rect.fromLTWH(
              off.dx - 6,
              off.dy - 4,
              rackTp.width + 12,
              rackTp.height + 8,
            ),
            const Radius.circular(6),
          );
          canvas.drawRRect(pill, Paint()..color = const Color(0xFFEFEFEF));
          rackTp.paint(canvas, off);
        }
      }

      // split guide for THIS object (drawn in local space, horizontal line)
      if (splitTargetObjectId == o.id && splitLocalZ != null) {
        final zLocalPx = (splitLocalZ! * pixelsPerMeter).clamp(
          -l / 2.0,
          l / 2.0,
        );
        final guidePaint = Paint()
          ..color = const Color(0xFF1976D2)
          ..strokeWidth = 2.0;
        final p1 = Offset(rect.left, zLocalPx);
        final p2 = Offset(rect.right, zLocalPx);
        canvas.drawLine(p1, p2, guidePaint);

        final handle = Paint()
          ..color = const Color(0xFF1976D2).withOpacity(0.25)
          ..strokeWidth = 6.0;
        canvas.drawLine(
          Offset(0, zLocalPx - 14),
          Offset(0, zLocalPx + 14),
          handle,
        );
      }

      canvas.restore();
    }
  }

  List<Offset> _allCanvasCorners() {
    final corners = <Offset>[];
    for (final o in objects) {
      final pts =
          objectFootprints[o.id]?.map((p) => Offset(p.x, p.z)).toList() ??
          _objectFootprintWorld(o);
      corners.addAll(
        pts.map((p) => Offset(_toCanvasX(p.dx), _toCanvasY(p.dy))),
      );
    }
    for (final f in floors) {
      corners.addAll(
        f.points.map((p) => Offset(_toCanvasX(p.x), _toCanvasY(p.z))),
      );
    }
    return corners;
  }

  List<Offset> _computeHullCanvasCorners() {
    final pts = _allCanvasCorners();
    if (pts.length <= 1) return pts;
    final points = List<Offset>.from(pts)
      ..sort(
        (a, b) => a.dx == b.dx ? a.dy.compareTo(b.dy) : a.dx.compareTo(b.dx),
      );
    double cross(Offset o, Offset a, Offset b) =>
        (a.dx - o.dx) * (b.dy - o.dy) - (a.dy - o.dy) * (b.dx - o.dx);
    final lower = <Offset>[];
    for (final p in points) {
      while (lower.length >= 2 &&
          cross(lower[lower.length - 2], lower.last, p) <= 0) {
        lower.removeLast();
      }
      lower.add(p);
    }
    final upper = <Offset>[];
    for (int i = points.length - 1; i >= 0; i--) {
      final p = points[i];
      while (upper.length >= 2 &&
          cross(upper[upper.length - 2], upper.last, p) <= 0) {
        upper.removeLast();
      }
      upper.add(p);
    }
    lower.removeLast();
    upper.removeLast();
    return [...lower, ...upper];
  }

  List<Offset> _expandPolygonFromCentroid(List<Offset> poly, double pad) {
    if (poly.isEmpty) return poly;
    double sx = 0, sy = 0;
    for (final p in poly) {
      sx += p.dx;
      sy += p.dy;
    }
    final c = Offset(sx / poly.length, sy / poly.length);
    return poly.map((p) {
      final v = p - c;
      final len = v.distance;
      if (len < 1e-6) return p;
      return p + v / len * pad;
    }).toList();
  }

  double _polygonAreaXZ(List<XZPoint> pts) {
    if (pts.length < 3) return 0.0;
    double sum = 0.0;
    for (var i = 0; i < pts.length; i++) {
      final p1 = pts[i];
      final p2 = pts[(i + 1) % pts.length];
      sum += (p1.x * p2.z) - (p2.x * p1.z);
    }
    return sum / 2.0;
  }

  /// Build a path for the floor polygon; if points are degenerate/colinear,
  /// fall back to a small padded rectangle so the floor remains visible.
  Path? _buildFloorPath(List<XZPoint> pts) {
    if (pts.isEmpty) return null;
    final area = _polygonAreaXZ(pts).abs();
    if (pts.length >= 3 && area > 1e-4) {
      return Path()
        ..addPolygon(
          pts.map((p) => Offset(_toCanvasX(p.x), _toCanvasY(p.z))).toList(),
          true,
        );
    }

    // Fallback: use hull of existing geometry (objects/walls/floors) if it exists.
    final hull = _computeHullCanvasCorners();
    if (hull.length >= 3) {
      return Path()..addPolygon(hull, true);
    }

    // Last resort: small padded rect around the tiny extent so something shows.
    double minX = pts.first.x, maxX = pts.first.x;
    double minZ = pts.first.z, maxZ = pts.first.z;
    for (final p in pts) {
      minX = math.min(minX, p.x);
      maxX = math.max(maxX, p.x);
      minZ = math.min(minZ, p.z);
      maxZ = math.max(maxZ, p.z);
    }
    const minExtentM = 0.25; // 25 cm safety extent
    final dx = math.max((maxX - minX), minExtentM) / 2.0;
    final dz = math.max((maxZ - minZ), minExtentM) / 2.0;
    final cx = (minX + maxX) / 2.0;
    final cz = (minZ + maxZ) / 2.0;
    final left = _toCanvasX(cx - dx);
    final right = _toCanvasX(cx + dx);
    final top = _toCanvasY(cz - dz);
    final bottom = _toCanvasY(cz + dz);
    return Path()..addRect(Rect.fromLTRB(left, top, right, bottom));
  }

  @override
  bool shouldRepaint(covariant FloorPlanPainter old) {
    return old.objects != objects ||
        old.walls != walls ||
        old.floors != floors ||
        old.objectFootprints != objectFootprints ||
        old.rackMetas != rackMetas ||
        old.pixelsPerMeter != pixelsPerMeter ||
        old.minX != minX ||
        old.minZ != minZ ||
        old.canvasSize != canvasSize ||
        old.mirrorX != mirrorX ||
        old.mirrorZ != mirrorZ ||
        old.showFakeWalls != showFakeWalls ||
        old.wallThicknessPx != wallThicknessPx ||
        old.wallPaddingPx != wallPaddingPx ||
        old.backgroundColor != backgroundColor ||
        old.selectedObjectId != selectedObjectId ||
        old.selectedFillColor != selectedFillColor ||
        old.selectedStrokeColor != selectedStrokeColor ||
        old.selectedStrokeWidth != selectedStrokeWidth ||
        old.splitTargetObjectId != splitTargetObjectId ||
        old.splitLocalZ != splitLocalZ;
  }
}

double _yawFromMatrix(List<double> m) => math.atan2(m[8], m[0]);

/// Transforms object local footprint corners (±length/2, ±width/2) into world
/// XZ space using the full 4x4 transform matrix. This keeps the 2D snapshot
/// aligned with the 3D orientation when USDZ footprints are absent.
List<Offset> _objectFootprintWorld(ScannedObject o) {
  if (o.transformMatrix.length < 16) return const [];
  final m = o.transformMatrix;
  final hx = o.dimensions.length / 2.0;
  final hz = o.dimensions.width / 2.0;
  final corners = <Offset>[];
  const signs = [
    Offset(1, 1),
    Offset(-1, 1),
    Offset(-1, -1),
    Offset(1, -1),
  ];

  for (final s in signs) {
    final lx = hx * s.dx;
    final lz = hz * s.dy;
    final wx = m[0] * lx + m[4] * 0 + m[8] * lz + m[12];
    final wz = m[2] * lx + m[6] * 0 + m[10] * lz + m[14];
    corners.add(Offset(wx, wz));
  }
  return corners;
}
