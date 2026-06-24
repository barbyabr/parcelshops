import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'package:slam_test/src/features/scan_parcelshop/data/room_shell_models.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';
import 'package:flutter_roomplan/flutter_roomplan.dart';
import 'package:flutter/services.dart';

class RoomScanResult {
  RoomScanResult({
    required this.usdzPath,
    required this.objects,
    required this.walls,
    required this.floors,
    this.objectFootprints = const {},
  });

  final String usdzPath;
  final List<ScannedObject> objects;
  final List<WallSegment> walls;
  final List<FloorPolygon> floors;
  /// Map of objectId -> footprint points (world XZ) derived from USDZ.
  final Map<String, List<XZPoint>> objectFootprints;

  String get objectsJson =>
      jsonEncode({'objects': objects.map((o) => o.toJson()).toList()});
}

/// Thin wrapper around the flutter_roomplan plugin that normalizes captured
/// geometry into the app's models (objects + walls/floors).
class RoomPlanScanner {
  RoomPlanScanner({
    FlutterRoomplan? roomplan,
    this.timeout = const Duration(minutes: 5),
  }) : _roomplan = roomplan ?? FlutterRoomplan();

  final FlutterRoomplan _roomplan;
  final Duration timeout;

  /// Starts a scan and returns normalized data plus the USDZ file path.
  /// Returns null when the scan is cancelled or produces no usable geometry.
  Future<RoomScanResult?> scan({bool enableMultiRoom = false}) async {
    final supported = await _roomplan.isSupported();
    if (!supported) {
      throw StateError(
        'RoomPlan not supported on this device (iOS 16+ with LiDAR required).',
      );
    }

    final completer = Completer<RoomScanResult?>();

    _roomplan.onRoomCaptureFinished(() async {
      try {
        final usdzPath = await _roomplan.getUsdzFilePath();
        final jsonPath = await _roomplan.getJsonFilePath();
        if (usdzPath == null || jsonPath == null) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }

        final rawJson = await File(jsonPath).readAsString();
        final parsed = _parseRoomPlan(rawJson);
        final footprint = await _tryFootprintFromUsdz(usdzPath);

        final mergedWalls =
            parsed.walls.isNotEmpty ? parsed.walls : footprint.walls;
        final mergedFloors =
            parsed.floors.isNotEmpty ? parsed.floors : footprint.floors;

        if (parsed.objects.isEmpty &&
            mergedWalls.isEmpty &&
            mergedFloors.isEmpty) {
          if (!completer.isCompleted) completer.complete(null);
          return;
        }

        if (!completer.isCompleted) {
          completer.complete(
            RoomScanResult(
              usdzPath: usdzPath,
              objects: parsed.objects,
              walls: mergedWalls,
              floors: mergedFloors,
              objectFootprints: footprint.objects,
            ),
          );
        }
      } catch (e, st) {
        if (!completer.isCompleted) completer.completeError(e, st);
      }
    });

    try {
      await _roomplan.startScan(enableMultiRoom: enableMultiRoom);
    } catch (e, st) {
      if (!completer.isCompleted) completer.completeError(e, st);
    }

    return completer.future.timeout(timeout, onTimeout: () => null);
  }

  _ParsedRoomPlan _parseRoomPlan(String jsonString) {
    final decoded = jsonDecode(jsonString);
    final rooms = <Map<String, dynamic>>[];

    if (decoded is List) {
      for (final room in decoded) {
        if (room is Map<String, dynamic>) rooms.add(room);
      }
    } else if (decoded is Map<String, dynamic>) {
      rooms.add(decoded);
    }

    final objects = <ScannedObject>[];
    final walls = <WallSegment>[];
    final floors = <FloorPolygon>[];

    for (final room in rooms) {
      final rawObjects = room['objects'];
      if (rawObjects is List) {
        for (final raw in rawObjects) {
          final mapped = _mapObject(raw);
          if (mapped != null) objects.add(mapped);
        }
      }

      final roomWalls = _parseWalls(room['walls']);
      walls.addAll(roomWalls);

      final floor = _parseFloor(room['floor']);
      if (floor != null) floors.add(floor);
      final floorsRaw = room['floors'];
      if (floorsRaw is List) {
        for (final f in floorsRaw) {
          final parsedFloor = _parseFloor(f);
          if (parsedFloor != null) floors.add(parsedFloor);
        }
      }

      // iOS 17 RoomPlan can encode floor surfaces inside a `surfaces` array.
      final surfaces = room['surfaces'];
      if (surfaces is List) {
        for (final surf in surfaces) {
          if (surf is! Map<String, dynamic>) continue;
          final cat = (surf['category'] ?? surf['type'])?.toString().toLowerCase();
          if (cat == 'floor') {
            final parsed = _parseFloor(surf);
            if (parsed != null) floors.add(parsed);
          }
        }
      }
    }

    return _ParsedRoomPlan(objects: objects, walls: walls, floors: floors);
  }

  ScannedObject? _mapObject(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final id = raw['identifier'] ?? raw['id'];
    final type = raw['category'] ?? raw['type'];
    final dims = _parseDimensions(raw['dimensions']);
    final transform = _parseTransform(
      raw['transform'] ?? raw['transformMatrix'],
    );

    if (id == null || type == null || dims == null || transform == null) {
      return null;
    }

    final manualId = raw['manualId'] as String? ?? '';
    final parcelIds =
        (raw['parcelIds'] as List?)?.whereType<String>().toList() ?? [];

    return ScannedObject(
      id: '$id',
      type: '$type',
      dimensions: Dimensions(length: dims[0], width: dims[1], height: dims[2]),
      transformMatrix: transform,
      manualId: manualId,
      parcelIds: parcelIds,
    );
  }

  List<WallSegment> _parseWalls(dynamic raw) {
    final segments = <WallSegment>[];
    if (raw is! List) return segments;

    for (final wall in raw) {
      if (wall is! Map<String, dynamic>) continue;
      final wallId =
          wall['identifier'] ?? wall['id'] ?? 'wall_${segments.length}';
      final curveRaw = wall['curve'];
      final curve = curveRaw is Map<String, dynamic>
          ? curveRaw
          : <String, dynamic>{};
      final start = _extractPoint(curve['start'] ?? wall['start']);
      final end = _extractPoint(curve['end'] ?? wall['end']);
      XZPoint? s = start;
      XZPoint? e = end;

      final polygonPoints = _parsePointList(
        wall['polygonCorners'] ?? wall['vertices'],
      );

      if ((s == null || e == null) && polygonPoints.length >= 2) {
        final unique = _dedupePoints(polygonPoints);
        if (unique.length >= 2) {
          s ??= unique.first;
          e ??= unique[1];
        }
      }

      if (s == null || e == null) {
        final vertsRaw = wall['vertices'];
        if (vertsRaw is List && vertsRaw.length >= 2) {
          s = _extractPoint(vertsRaw.first);
          e = _extractPoint(vertsRaw.last);
        }
      }

      if (s == null || e == null) continue;

      final height = (wall['height'] as num?)?.toDouble() ??
          (_parseDimensions(wall['dimensions'])?[1]);
      segments.add(
        WallSegment(id: '$wallId', start: s, end: e, height: height),
      );
    }
    return segments;
  }

  FloorPolygon? _parseFloor(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final verts = raw['polygonCorners'] ?? raw['vertices'] ?? raw['points'];
    final points = _parsePointList(verts);
    if (points.length < 3) return null;
    return FloorPolygon(points: _dedupePoints(points));
  }

  XZPoint? _extractPoint(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final x = (raw['x'] as num?)?.toDouble();
      final z = (raw['z'] as num?)?.toDouble();
      if (x == null || z == null) return null;
      return XZPoint(x: x, z: z);
    }
    if (raw is List) {
      final values = raw.whereType<num>().map((e) => e.toDouble()).toList();
      if (values.length >= 3) {
        return XZPoint(x: values[0], z: values[2]);
      }
      if (values.length >= 2) {
        return XZPoint(x: values[0], z: values[1]);
      }
    }
    return null;
  }

  List<XZPoint> _parsePointList(dynamic raw) {
    if (raw is! List) return const [];
    return raw.map(_extractPoint).whereType<XZPoint>().toList();
  }

  List<XZPoint> _dedupePoints(List<XZPoint> points) {
    const precision = 1e-5;
    final seen = <String>{};
    final result = <XZPoint>[];
    for (final p in points) {
      final key =
          '${(p.x / precision).round()}:${(p.z / precision).round()}';
      if (seen.add(key)) {
        result.add(p);
      }
    }
    return result;
  }

  List<double>? _parseDimensions(dynamic raw) {
    if (raw is Map<String, dynamic>) {
      final length = (raw['length'] as num?)?.toDouble();
      final width = (raw['width'] as num?)?.toDouble();
      final height = (raw['height'] as num?)?.toDouble();
      if (length != null && width != null && height != null) {
        return [length, width, height];
      }
    } else if (raw is List) {
      final values = raw.whereType<num>().map((e) => e.toDouble()).toList();
      if (values.length >= 3) {
        return values.take(3).toList();
      }
    }
    return null;
  }

  List<double>? _parseTransform(dynamic raw) {
    if (raw is List) {
      if (raw.isNotEmpty && raw.first is List) {
        final flattened = raw
            .whereType<List>()
            .expand((row) => row.whereType<num>())
            .map((e) => e.toDouble())
            .toList();
        if (flattened.length >= 16) return flattened.take(16).toList();
      } else {
        final flattened = raw
            .whereType<num>()
            .map((e) => e.toDouble())
            .toList();
        if (flattened.length >= 16) return flattened.take(16).toList();
      }
    }
    return null;
  }

  Future<_ParsedFootprint> _tryFootprintFromUsdz(String path) async {
    try {
      const channel = MethodChannel('slam/roomplan/footprint');
      final raw = await channel.invokeMethod<Map<dynamic, dynamic>>(
        'extractFootprint',
        {'path': path},
      );
      if (raw == null) return const _ParsedFootprint();
      final floorsRaw = raw['floors'] as List?;
      final wallsRaw = raw['walls'] as List?;
       final objsRaw = raw['objects'] as List?;

      final floors = floorsRaw
              ?.whereType<Map>()
              .map((f) => _parseFloor(Map<String, dynamic>.from(f)))
              .whereType<FloorPolygon>()
              .toList() ??
          const <FloorPolygon>[];

      final walls = wallsRaw
              ?.whereType<Map>()
              .map((w) => WallSegment.fromJson(
                    Map<String, dynamic>.from(w),
                  ))
              .toList() ??
          const <WallSegment>[];

      final objFootprints = <String, List<XZPoint>>{};
      if (objsRaw != null) {
        for (final o in objsRaw.whereType<Map>()) {
          final id = o['id']?.toString() ?? '';
          final ptsRaw = o['points'] as List?;
          if (id.isEmpty || ptsRaw == null) continue;
          final pts = ptsRaw
              .whereType<Map>()
              .map((p) => _extractPoint(Map<String, dynamic>.from(p)))
              .whereType<XZPoint>()
              .toList();
          if (pts.length >= 3) {
            objFootprints[id] = pts;
          }
        }
      }

      return _ParsedFootprint(
        floors: floors,
        walls: walls,
        objects: objFootprints,
      );
    } catch (_) {
      return const _ParsedFootprint();
    }
  }
}

class _ParsedRoomPlan {
  _ParsedRoomPlan({
    required this.objects,
    required this.walls,
    required this.floors,
  });

  final List<ScannedObject> objects;
  final List<WallSegment> walls;
  final List<FloorPolygon> floors;
}

class _ParsedFootprint {
  const _ParsedFootprint({
    this.floors = const [],
    this.walls = const [],
    this.objects = const {},
  });
  final List<FloorPolygon> floors;
  final List<WallSegment> walls;
  final Map<String, List<XZPoint>> objects;
}
