// features/layout_viewer/presentation/widgets/floor_plan_2d_view.dart
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/room_shell_models.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';
import 'floor_plan_painter.dart';

typedef WorldTapCallback = void Function(Offset worldXZ);
typedef SelectCallback = void Function(ScannedObject? obj);
typedef SplitConfirmLocalCallback =
    void Function(String objectId, double splitLocalZ);

class FloorPlan2DView extends StatefulWidget {
  final List<ScannedObject> objects;
  final List<WallSegment> walls;
  final List<FloorPolygon> floors;
  final Map<String, List<XZPoint>> objectFootprints;
  final Map<String, RackMeta> rackMetas;

  final double pixelsPerMeter;
  final double paddingMeters;
  final bool mirrorX;
  final bool mirrorZ;
  final double minScale;
  final double maxScale;
  final bool fitOnLoad;
  final double fitZoomBias;

  final bool showFakeWalls;
  final double wallThicknessPx;
  final double wallPaddingPx;
  final bool makeSquareCanvas;

  final Color backgroundColor;

  final WorldTapCallback? onTapWorld;
  final SelectCallback? onSelect;

  final String? selectedObjectId;
  final Color selectedFillColor;
  final Color selectedStrokeColor;
  final double selectedStrokeWidth;

  final String? splitTargetObjectId;
  final SplitConfirmLocalCallback? onSplitConfirmedLocal;

  const FloorPlan2DView({
    super.key,
    required this.objects,
    this.walls = const [],
    this.floors = const [],
    this.objectFootprints = const {},
    this.rackMetas = const {},
    this.pixelsPerMeter = 150,
    this.paddingMeters = 0.6,
    this.mirrorX = false,
    this.mirrorZ = false,
    this.minScale = 0.02,
    this.maxScale = 8.0,
    this.fitOnLoad = true,
    this.fitZoomBias = 1.1,
    this.showFakeWalls = true,
    this.wallThicknessPx = 12.0,
    this.wallPaddingPx = 10.0,
    this.makeSquareCanvas = true,
    this.backgroundColor = Colors.transparent,
    this.onTapWorld,
    this.onSelect,
    this.selectedObjectId,
    this.selectedFillColor = const Color(0xFF42A5F5),
    this.selectedStrokeColor = const Color(0xFF1E88E5),
    this.selectedStrokeWidth = 3.0,
    this.splitTargetObjectId,
    this.onSplitConfirmedLocal,
  });

  @override
  State<FloorPlan2DView> createState() => _FloorPlan2DViewState();
}

class _FloorPlan2DViewState extends State<FloorPlan2DView> {
  late double _minX, _maxX, _minZ, _maxZ;
  late Size _worldSizeM;
  late Size _canvasSizePx;

  Matrix4 _viewM = Matrix4.identity();

  Offset _lastFocal = Offset.zero;
  double _lastScaleFactor = 1.0;
  double _lastRotation = 0.0;

  bool _didFitOnce = false;
  Size _lastViewport = Size.zero;

  // Split state
  double? _splitLocalZ; // meters, in target rack's local Z
  bool _isSplitting = false;
  ScannedObject? _splitTarget;

  @override
  void initState() {
    super.initState();
    _computeBounds();
  }

  @override
  void didUpdateWidget(covariant FloorPlan2DView old) {
    super.didUpdateWidget(old);
    if (old.objects != widget.objects ||
        old.walls != widget.walls ||
        old.floors != widget.floors ||
        old.objectFootprints != widget.objectFootprints ||
        old.pixelsPerMeter != widget.pixelsPerMeter ||
        old.paddingMeters != widget.paddingMeters ||
        old.mirrorX != widget.mirrorX ||
        old.mirrorZ != widget.mirrorZ ||
        old.showFakeWalls != widget.showFakeWalls ||
        old.wallThicknessPx != widget.wallThicknessPx ||
        old.wallPaddingPx != widget.wallPaddingPx ||
        old.makeSquareCanvas != widget.makeSquareCanvas ||
        old.rackMetas != widget.rackMetas) {
      _computeBounds();
      _didFitOnce = false;
    }
    if (old.splitTargetObjectId != widget.splitTargetObjectId) {
      _splitLocalZ = null;
      _isSplitting = false;
      _splitTarget = null;
    }
  }

  void _computeBounds() {
    double minX = double.infinity, maxX = -double.infinity;
    double minZ = double.infinity, maxZ = -double.infinity;

    void expand(double x, double z) {
      minX = math.min(minX, x);
      maxX = math.max(maxX, x);
      minZ = math.min(minZ, z);
      maxZ = math.max(maxZ, z);
    }

    for (final o in widget.objects) {
      final fpOffsets = widget.objectFootprints[o.id]
              ?.map((p) => Offset(p.x, p.z))
              .toList() ??
          _footprintFromObject(o);
      for (final p in fpOffsets) {
        expand(p.dx, p.dy);
      }
    }

    for (final wall in widget.walls) {
      expand(wall.start.x, wall.start.z);
      expand(wall.end.x, wall.end.z);
    }

    for (final floor in widget.floors) {
      for (final p in floor.points) {
        expand(p.x, p.z);
      }
    }

    if (minX == double.infinity ||
        maxX == -double.infinity ||
        minZ == double.infinity ||
        maxZ == -double.infinity) {
      _minX = _maxX = _minZ = _maxZ = 0;
      _worldSizeM = const Size(1, 1);
      _canvasSizePx = Size(
        _worldSizeM.width * widget.pixelsPerMeter,
        _worldSizeM.height * widget.pixelsPerMeter,
      );
      if (widget.makeSquareCanvas) {
        final side = math.max(_canvasSizePx.width, _canvasSizePx.height);
        _canvasSizePx = Size(side, side);
      }
      return;
    }

    minX -= widget.paddingMeters;
    maxX += widget.paddingMeters;
    minZ -= widget.paddingMeters;
    maxZ += widget.paddingMeters;

    _minX = minX;
    _maxX = maxX;
    _minZ = minZ;
    _maxZ = maxZ;

    _worldSizeM = Size(maxX - minX, maxZ - minZ);
    _canvasSizePx = Size(
      (_worldSizeM.width * widget.pixelsPerMeter).clamp(50.0, 50000.0),
      (_worldSizeM.height * widget.pixelsPerMeter).clamp(50.0, 50000.0),
    );

    if (widget.makeSquareCanvas) {
      final side = math.max(_canvasSizePx.width, _canvasSizePx.height);
      _canvasSizePx = Size(side, side);
    }
  }

  double _toWorldX(double canvasX) {
    final nx = widget.mirrorX ? (_canvasSizePx.width - canvasX) : canvasX;
    return _minX + nx / widget.pixelsPerMeter;
  }

  double _toWorldZ(double canvasY) {
    final ny = widget.mirrorZ ? (_canvasSizePx.height - canvasY) : canvasY;
    return _minZ + ny / widget.pixelsPerMeter;
  }

  ScannedObject? _hitTestWorld(Offset world) {
    for (final o in widget.objects) {
      final cx = o.transformMatrix[12];
      final cz = o.transformMatrix[14];
      final w = o.dimensions.width;
      final l = o.dimensions.length;
      final yaw = _yawFromMatrix(o.transformMatrix);

      final dx = world.dx - cx;
      final dz = world.dy - cz;
      final cosA = math.cos(yaw);
      final sinA = math.sin(yaw);
      final lx = dx * cosA + dz * sinA;
      final lz = -dx * sinA + dz * cosA;

      if (lx.abs() <= w / 2.0 && lz.abs() <= l / 2.0) {
        return o;
      }
    }
    return null;
  }

  void _applyFit(Size viewport) {
    if (viewport.width <= 0 || viewport.height <= 0) return;
    final childW = _canvasSizePx.width;
    final childH = _canvasSizePx.height;
    final sx = viewport.width / childW;
    final sy = viewport.height / childH;
    final s = (math.min(sx, sy) * 0.98 * widget.fitZoomBias).clamp(
      widget.minScale,
      widget.maxScale,
    );
    final dx = (viewport.width - childW * s) / 2.0;
    final dy = (viewport.height - childH * s) / 2.0;
    setState(() {
      _viewM = Matrix4.identity()
        ..translate(dx, dy)
        ..scale(s, s);
    });
  }

  void _toggleFit(Size viewport) {
    final currentScale = _viewM.getMaxScaleOnAxis();
    if ((currentScale - 1.0).abs() < 0.08) {
      _applyFit(viewport);
    } else {
      final cw = _canvasSizePx.width, ch = _canvasSizePx.height;
      final dx = (viewport.width - cw) / 2.0;
      final dy = (viewport.height - ch) / 2.0;
      setState(() {
        _viewM = Matrix4.identity()..translate(dx, dy);
      });
    }
  }

  void _applyDelta({
    required Offset focalInScreen,
    double scaleDelta = 1.0,
    double rotationDelta = 0.0,
    Offset translationDelta = Offset.zero,
  }) {
    final currentScale = _viewM.getMaxScaleOnAxis();
    double targetScale = (currentScale * scaleDelta).clamp(
      widget.minScale,
      widget.maxScale,
    );
    if (targetScale != currentScale * scaleDelta) {
      scaleDelta = targetScale / currentScale;
    }

    final m = Matrix4.identity()
      ..translate(focalInScreen.dx, focalInScreen.dy)
      ..rotateZ(rotationDelta)
      ..scale(scaleDelta, scaleDelta)
      ..translate(-focalInScreen.dx, -focalInScreen.dy)
      ..translate(translationDelta.dx, translationDelta.dy);

    setState(() {
      _viewM = m.multiplied(_viewM);
    });
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final viewport = Size(constraints.maxWidth, constraints.maxHeight);

        if (widget.fitOnLoad &&
            viewport.width > 0 &&
            viewport.height > 0 &&
            (!_didFitOnce || _lastViewport != viewport)) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            _applyFit(viewport);
            _didFitOnce = true;
            _lastViewport = viewport;
          });
        }

        return GestureDetector(
          behavior: HitTestBehavior.opaque,

          onTapUp: (d) {
            if (widget.splitTargetObjectId != null) {
              return; // ignore while armed
            }
            final inv = Matrix4.inverted(_viewM);
            final local = MatrixUtils.transformPoint(inv, d.localPosition);
            final world = Offset(_toWorldX(local.dx), _toWorldZ(local.dy));
            widget.onTapWorld?.call(world);
            widget.onSelect?.call(_hitTestWorld(world));
          },

          onDoubleTap: () => _toggleFit(viewport),

          onScaleStart: (details) {
            _lastFocal = details.focalPoint;
            _lastScaleFactor = 1.0;
            _lastRotation = 0.0;

            _isSplitting = false;
            _splitTarget = null;

            if (widget.splitTargetObjectId != null) {
              _splitTarget = widget.objects
                  .where((o) => o.id == widget.splitTargetObjectId)
                  .cast<ScannedObject?>()
                  .firstOrNull;
              if (_splitTarget != null) {
                final inv = Matrix4.inverted(_viewM);
                final localCanvas = MatrixUtils.transformPoint(
                  inv,
                  details.localFocalPoint,
                );
                final world = Offset(
                  _toWorldX(localCanvas.dx),
                  _toWorldZ(localCanvas.dy),
                );

                final yaw = _yawFromMatrix(_splitTarget!.transformMatrix);
                final dx = world.dx - _splitTarget!.transformMatrix[12];
                final dz = world.dy - _splitTarget!.transformMatrix[14];
                final cosA = math.cos(yaw);
                final sinA = math.sin(yaw);
                final lx = dx * cosA + dz * sinA;
                final lz = -dx * sinA + dz * cosA;

                if (lx.abs() <= _splitTarget!.dimensions.width / 2.0 &&
                    lz.abs() <= _splitTarget!.dimensions.length / 2.0) {
                  _isSplitting = true;
                  setState(() {
                    _splitLocalZ = lz.clamp(
                      -_splitTarget!.dimensions.length / 2.0,
                      _splitTarget!.dimensions.length / 2.0,
                    );
                  });
                }
              }
            }
          },

          onScaleUpdate: (details) {
            if (_isSplitting &&
                details.pointerCount == 1 &&
                _splitTarget != null) {
              final inv = Matrix4.inverted(_viewM);
              final localCanvas = MatrixUtils.transformPoint(
                inv,
                details.localFocalPoint,
              );
              final world = Offset(
                _toWorldX(localCanvas.dx),
                _toWorldZ(localCanvas.dy),
              );

              final yaw = _yawFromMatrix(_splitTarget!.transformMatrix);
              final dx = world.dx - _splitTarget!.transformMatrix[12];
              final dz = world.dy - _splitTarget!.transformMatrix[14];
              final cosA = math.cos(yaw);
              final sinA = math.sin(yaw);
              final lz = (-dx * sinA + dz * cosA);

              setState(() {
                _splitLocalZ = lz.clamp(
                  -_splitTarget!.dimensions.length / 2.0,
                  _splitTarget!.dimensions.length / 2.0,
                );
              });
              return; // don't transform canvas while dragging split
            }

            final focal = details.focalPoint;
            final scaleDelta = details.scale / _lastScaleFactor;
            final rotationDelta = details.rotation - _lastRotation;
            final translationDelta = focal - _lastFocal;

            _applyDelta(
              focalInScreen: focal,
              scaleDelta: scaleDelta,
              rotationDelta: rotationDelta,
              translationDelta: translationDelta,
            );

            _lastFocal = focal;
            _lastScaleFactor = details.scale;
            _lastRotation = details.rotation;
          },

          onScaleEnd: (_) {
            if (_isSplitting &&
                _splitLocalZ != null &&
                widget.onSplitConfirmedLocal != null) {
              final id = widget.splitTargetObjectId!;
              final z = _splitLocalZ!;
              _isSplitting = false;
              _splitTarget = null;
              _splitLocalZ = null;
              widget.onSplitConfirmedLocal!(id, z);
              return;
            }
            _lastScaleFactor = 1.0;
            _lastRotation = 0.0;
          },

          child: Transform(
            transform: _viewM,
            child: CustomPaint(
              size: _canvasSizePx,
              painter: FloorPlanPainter(
                objects: widget.objects,
                walls: widget.walls,
                floors: widget.floors,
                objectFootprints: widget.objectFootprints,
                rackMetas: widget.rackMetas,
                pixelsPerMeter: widget.pixelsPerMeter,
                minX: _minX,
                minZ: _minZ,
                canvasSize: _canvasSizePx,
                mirrorX: widget.mirrorX,
                mirrorZ: widget.mirrorZ,
                showFakeWalls: widget.showFakeWalls,
                wallThicknessPx: widget.wallThicknessPx,
                wallPaddingPx: widget.wallPaddingPx,
                backgroundColor: widget.backgroundColor,
                selectedObjectId: widget.selectedObjectId,
                selectedFillColor: widget.selectedFillColor,
                selectedStrokeColor: widget.selectedStrokeColor,
                selectedStrokeWidth: widget.selectedStrokeWidth,
                splitTargetObjectId: widget.splitTargetObjectId,
                splitLocalZ: _splitLocalZ,
              ),
            ),
          ),
        );
      },
    );
  }
}

extension _FirstOrNull<E> on Iterable<E> {
  E? get firstOrNull => isEmpty ? null : first;
}

double _yawFromMatrix(List<double> m) => math.atan2(m[8], m[0]);

List<Offset> _footprintFromObject(ScannedObject o) {
  if (o.transformMatrix.length < 16) return const [];
  final m = o.transformMatrix;
  final hx = o.dimensions.length / 2.0;
  final hz = o.dimensions.width / 2.0;
  const signs = [
    Offset(1, 1),
    Offset(-1, 1),
    Offset(-1, -1),
    Offset(1, -1),
  ];
  return signs.map((s) {
    final lx = hx * s.dx;
    final lz = hz * s.dy;
    final wx = m[0] * lx + m[4] * 0 + m[8] * lz + m[12];
    final wz = m[2] * lx + m[6] * 0 + m[10] * lz + m[14];
    return Offset(wx, wz);
  }).toList();
}
