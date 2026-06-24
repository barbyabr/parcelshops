import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/widgets/rack_scatch.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';

class RackViewSheet extends StatefulWidget {
  final ScannedObject object;
  final RackMeta? meta;
  final int binsPerShelf;

  /// Called when user confirms a VERTICAL split. Argument is split position
  /// in rack-local X (meters), where -W/2 is left and +W/2 is right.
  final Future<void> Function(double splitLocalX)? onConfirmSplitX;

  const RackViewSheet({
    super.key,
    required this.object,
    required this.meta,
    this.binsPerShelf = 8,
    this.onConfirmSplitX,
  });

  @override
  State<RackViewSheet> createState() => _RackViewSheetState();
}

class _RackViewSheetState extends State<RackViewSheet> {
  Matrix4 _viewM = Matrix4.identity();
  Offset _lastFocal = Offset.zero;
  double _lastScale = 1.0;
  double _lastRot = 0.0;
  bool _fitDone = false;

  // vertical split UX
  bool _splitMode = false;
  double? _splitLocalX; // meters in [-W/2, +W/2]
  bool _isDraggingSplit = false;

  static const Size _sketchSize = Size(460, 300);

  @override
  Widget build(BuildContext context) {
    final mq = MediaQuery.of(context);
    final title = (widget.meta?.rackId.isNotEmpty ?? false)
        ? widget.meta!.rackId
        : 'Rack';
    final rackWidthM = widget.object.dimensions.width;

    double clampX(double x) => x.clamp(-rackWidthM / 2.0, rackWidthM / 2.0);

    return DraggableScrollableSheet(
      initialChildSize: 0.75,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (ctx, scroll) {
        return Material(
          color: Colors.white,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.grey.shade400,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    if (widget.onConfirmSplitX != null)
                      TextButton.icon(
                        icon: Icon(_splitMode ? Icons.close : Icons.call_split),
                        label: Text(
                          _splitMode ? 'Cancel split' : 'Split (vertical)',
                        ),
                        onPressed: () {
                          setState(() {
                            if (_splitMode) {
                              _splitMode = false;
                              _splitLocalX = null;
                            } else {
                              _splitMode = true;
                              _splitLocalX ??= 0.0;
                            }
                          });
                        },
                      ),
                    IconButton(
                      icon: const Icon(Icons.center_focus_strong),
                      tooltip: 'Fit',
                      onPressed: () {
                        final box = context.findRenderObject() as RenderBox?;
                        if (box != null) {
                          final vp = Size(
                            box.size.width,
                            mq.size.height * 0.75 - 64,
                          );
                          _applyFit(vp, _sketchSize);
                        }
                      },
                    ),
                  ],
                ),
              ),

              if (_splitMode)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  color: const Color(0xFFE3F2FD),
                  child: Row(
                    children: [
                      const Icon(Icons.info_outline, size: 18),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _splitLocalX == null
                              ? 'Drag the vertical split line, then press Confirm.'
                              : 'Split at local X = ${_splitLocalX!.toStringAsFixed(3)} m',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      ElevatedButton.icon(
                        onPressed:
                            (_splitLocalX != null &&
                                widget.onConfirmSplitX != null)
                            ? () async => widget.onConfirmSplitX!(_splitLocalX!)
                            : null,
                        icon: const Icon(Icons.check),
                        label: const Text('Confirm'),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 4),

              // IMPORTANT: make the sheet content scrollable using `scroll`
              Expanded(
                child: ListView(
                  controller: scroll,
                  padding: EdgeInsets.zero,
                  children: [
                    SizedBox(
                      height: 400, // enough room for the interactive canvas
                      child: LayoutBuilder(
                        builder: (_, c) {
                          final vp = Size(c.maxWidth, c.maxHeight);
                          if (!_fitDone && vp.width > 0 && vp.height > 0) {
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              if (!mounted) return;
                              _applyFit(vp, _sketchSize);
                              _fitDone = true;
                            });
                          }

                          return GestureDetector(
                            behavior: HitTestBehavior.opaque,
                            onDoubleTap: () => _applyFit(vp, _sketchSize),

                            onScaleStart: (d) {
                              _lastFocal = d.focalPoint;
                              _lastScale = 1.0;
                              _lastRot = 0.0;
                              _isDraggingSplit =
                                  _splitMode && d.pointerCount == 1;
                            },

                            onScaleUpdate: (d) {
                              if (_splitMode &&
                                  _isDraggingSplit &&
                                  d.pointerCount == 1) {
                                final inv = Matrix4.inverted(_viewM);
                                final local = MatrixUtils.transformPoint(
                                  inv,
                                  d.localFocalPoint,
                                );

                                // map canvas x to local X in meters [-W/2..+W/2]
                                final centeredX =
                                    local.dx - _sketchSize.width / 2.0; // px
                                final norm =
                                    centeredX /
                                    (_sketchSize.width / 2.0); // -1..+1
                                final x = norm * (rackWidthM / 2.0); // meters

                                setState(() => _splitLocalX = clampX(x));
                                return;
                              }

                              // normal view transform
                              final focal = d.focalPoint;
                              final scaleDelta = d.scale / _lastScale;
                              final rotationDelta = d.rotation - _lastRot;
                              final translationDelta = focal - _lastFocal;

                              final m = Matrix4.identity()
                                ..translate(focal.dx, focal.dy)
                                ..rotateZ(rotationDelta)
                                ..scale(scaleDelta, scaleDelta)
                                ..translate(-focal.dx, -focal.dy)
                                ..translate(
                                  translationDelta.dx,
                                  translationDelta.dy,
                                );

                              setState(() => _viewM = m.multiplied(_viewM));
                              _lastFocal = d.focalPoint;
                              _lastScale = d.scale;
                              _lastRot = d.rotation;
                            },

                            onScaleEnd: (_) {
                              _lastScale = 1.0;
                              _lastRot = 0.0;
                              _isDraggingSplit = false;
                            },

                            child: Transform(
                              transform: _viewM,
                              child: Stack(
                                children: [
                                  Center(
                                    child: SimpleRackSketch(
                                      rackWidthM:
                                          widget.object.dimensions.width,
                                      rackLengthM:
                                          widget.object.dimensions.length,
                                      shelves: widget.meta?.shelves ?? 4,
                                      columns: 1,
                                      rackId: widget.meta?.rackId,
                                      rackSize: _sketchSize,
                                      // pixelsPerMeter: 300, // optional override
                                    ),
                                  ),
                                  if (_splitMode && _splitLocalX != null)
                                    Positioned.fill(
                                      child: CustomPaint(
                                        painter: _VerticalSplitOverlayPainter(
                                          sketchSize: _sketchSize,
                                          splitLocalX: _splitLocalX!,
                                          rackWidthM: rackWidthM,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    ),
                    const SizedBox(height: 12),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  void _applyFit(Size viewport, Size canvasSize) {
    final sx = viewport.width / canvasSize.width;
    final sy = viewport.height / canvasSize.height;
    final s = (math.min(sx, sy) * 0.95);
    final dx = (viewport.width - canvasSize.width * s) / 2.0;
    final dy = (viewport.height - canvasSize.height * s) / 2.0;
    setState(() {
      _viewM = Matrix4.identity()
        ..translate(dx, dy)
        ..scale(s, s);
    });
  }
}

class _VerticalSplitOverlayPainter extends CustomPainter {
  final Size sketchSize;
  final double splitLocalX; // meters in [-W/2, +W/2]
  final double rackWidthM;

  _VerticalSplitOverlayPainter({
    required this.sketchSize,
    required this.splitLocalX,
    required this.rackWidthM,
  });

  @override
  void paint(Canvas canvas, Size size) {
    // map local X [-W/2,+W/2] → canvas X
    final x = (splitLocalX / (rackWidthM / 2.0)) * (sketchSize.width / 2.0);
    final xCanvas = (sketchSize.width / 2.0) + x;

    final guide = Paint()
      ..color = const Color(0xFF1976D2)
      ..strokeWidth = 2.0;
    final grab = Paint()
      ..color = const Color(0xFF1976D2).withOpacity(0.25)
      ..strokeWidth = 8.0;

    final left = (size.width - sketchSize.width) / 2.0;
    final top = (size.height - sketchSize.height) / 2.0;
    final lineX = left + xCanvas;

    canvas.drawLine(
      Offset(lineX, top),
      Offset(lineX, top + sketchSize.height),
      guide,
    );

    final cy = size.height / 2.0;
    canvas.drawLine(Offset(lineX - 14, cy), Offset(lineX + 14, cy), grab);
  }

  @override
  bool shouldRepaint(covariant _VerticalSplitOverlayPainter old) {
    return old.splitLocalX != splitLocalX ||
        old.sketchSize != sketchSize ||
        old.rackWidthM != rackWidthM;
  }
}
