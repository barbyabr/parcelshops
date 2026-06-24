// lib/src/features/shelf_assign/presentation/screens/live_rack_scan_screen.dart
import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:slam_test/src/core/providers/firebase_providers.dart';

import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/scan_parcels/data/shelf_scan_store.dart';
import 'package:slam_test/src/features/scan_parcels/domain/bands_from_meta.dart';
import 'package:slam_test/src/features/scan_parcels/domain/shelf_types.dart';
import 'package:slam_test/src/features/scan_parcels/presentation/providers/rack_scan_provider.dart';
import 'package:slam_test/src/core/auth/auth_controller.dart';

class LiveScanSavedResult {
  final String scanId;
  final int shelvesDetected;
  final int parcelsDetected;
  LiveScanSavedResult({
    required this.scanId,
    required this.shelvesDetected,
    required this.parcelsDetected,
  });
}

class LiveRackScanScreen extends ConsumerStatefulWidget {
  final String parcelShopName; // shown in AppBar
  final String layoutId; // Firestore layout doc id
  final String rackObjectId; // The rack/object id inside this layout
  final RackMeta rackMeta; // To create shelf bands + labels
  final String? rackLetterBias;

  const LiveRackScanScreen({
    super.key,
    required this.parcelShopName,
    required this.layoutId,
    required this.rackObjectId,
    required this.rackMeta,
    this.rackLetterBias,
  });

  @override
  ConsumerState<LiveRackScanScreen> createState() => _LiveRackScanScreenState();
}

class _LiveRackScanScreenState extends ConsumerState<LiveRackScanScreen> {
  final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.normal,
    facing: CameraFacing.back,
    torchEnabled: false,
    formats: const [
      BarcodeFormat.qrCode,
      BarcodeFormat.code128,
      BarcodeFormat.code39,
      BarcodeFormat.ean8,
      BarcodeFormat.ean13,
      BarcodeFormat.upcA,
      BarcodeFormat.upcE,
      BarcodeFormat.itf,
      BarcodeFormat.pdf417,
      BarcodeFormat.dataMatrix,
      BarcodeFormat.aztec,
    ],
  );

  // Raw values
  final _shelfCodes = <String>{};
  final _parcelPayloads = <String>{};

  // Geometry (image-space centers computed from corners)
  final _shelfCenters = <String, Offset>{}; // code -> center
  final _qrCenters = <String, Offset>{}; // payload -> center

  DateTime _lastUiTick = DateTime.fromMillisecondsSinceEpoch(0);
  final _shelfRegex = RegExp(r'^[A-Za-z]{1,2}\d{1,2}$');
  bool _isSaving = false;

  /// Compute a center from Mobile Scanner's polygon corners.
  Offset? _centerOf(Barcode b) {
    // In mobile_scanner 3.x this is usually `corners`.
    final corners = b.corners; // List<Offset>? (can be null)
    if (corners.isEmpty) return null;
    double sx = 0, sy = 0;
    for (final p in corners) {
      sx += p.dx;
      sy += p.dy;
    }
    return Offset(sx / corners.length, sy / corners.length);
  }

  void _onDetect(BarcodeCapture capture) {
    bool changed = false;

    for (final b in capture.barcodes) {
      final raw = b.rawValue?.trim();
      if (raw == null || raw.isEmpty) continue;

      final center = _centerOf(b);

      final isQr = b.format == BarcodeFormat.qrCode;
      if (!isQr) {
        // Treat any non-QR barcode as shelf marker.
        final norm = raw.toUpperCase();
        if (_shelfCodes.add(norm)) changed = true;
        if (center != null) _shelfCenters[norm] = center;
      } else {
        // QR == parcel
        if (_parcelPayloads.add(raw)) changed = true;
        if (center != null) _qrCenters[raw] = center;
      }
    }

    if (!changed) return;

    final now = DateTime.now();
    if (now.difference(_lastUiTick).inMilliseconds > 100) {
      _lastUiTick = now;
      if (mounted) setState(() {});
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _toggleTorch() async {
    await _controller.toggleTorch();
    if (mounted) setState(() {});
  }

  Future<void> _switchCamera() async {
    await _controller.switchCamera();
    if (mounted) setState(() {});
  }

  // ---- Geometric assignment -------------------------------------------------

  /// Estimate a rack rectangle in image space using min/max of shelf code centers.
  Rect? _estimateRackRectFromShelves() {
    if (_shelfCenters.isEmpty) return null;
    double minX = double.infinity, maxX = -double.infinity;
    double minY = double.infinity, maxY = -double.infinity;

    for (final p in _shelfCenters.values) {
      minX = math.min(minX, p.dx);
      maxX = math.max(maxX, p.dx);
      minY = math.min(minY, p.dy);
      maxY = math.max(maxY, p.dy);
    }
    // small padding
    final padX = (maxX - minX) * 0.06;
    final padY = (maxY - minY) * 0.06;
    return Rect.fromLTRB(minX - padX, minY - padY, maxX + padX, maxY + padY);
  }

  /// Map a Y-coordinate to shelf index by slicing the rect into N horizontal bands.
  int? _bandIndexForPointY({
    required double y,
    required Rect rackRect,
    required int shelves,
    required bool topToBottom,
  }) {
    if (shelves <= 0) return null;
    final bandH = rackRect.height / shelves;
    final clampedY = y.clamp(rackRect.top, rackRect.bottom).toDouble();
    final zeroBasedTop = ((clampedY - rackRect.top) / bandH).floor();
    final idx = zeroBasedTop.clamp(0, shelves - 1);
    return topToBottom ? idx : (shelves - 1) - idx;
  }

  List<Assignment> _assignByGeometry({
    required Iterable<String> qrValues,
    required Map<String, Offset> qrCenters,
    required RackMeta meta,
    required Rect rackRect,
  }) {
    final shelves = meta.shelves;
    final topToBottom = meta.topToBottom;

    final out = <Assignment>[];
    for (final qr in qrValues) {
      final p = qrCenters[qr];
      if (p == null) continue;

      final idx = _bandIndexForPointY(
        y: p.dy,
        rackRect: rackRect,
        shelves: shelves,
        topToBottom: topToBottom,
      );
      if (idx == null) continue;

      final shelfId = meta.shelfLabel(idx); // e.g. A1, A2...
      out.add(
        Assignment(
          parcelQr: qr,
          shelfId: shelfId,
          shelfIndex: idx,
          confidence: 0.85, // geometry-derived confidence
        ),
      );
    }
    return out;
  }

  // ---- Firestore save -------------------------------------------------------

  Future<void> _saveAndClose() async {
    if (_isSaving) return;
    setState(() => _isSaving = true);

    final firestore = ref.read(firebaseFirestoreProvider);
    final store = ShelfScanStore(firestore);

    try {
      // 1) Build shelf bands from meta (A1..A{N}, honoring topToBottom)
      final bands = bandsFromMeta(widget.rackMeta);

      // 2) Estimate rack rect (image space) from shelf label detections
      final rackRect = _estimateRackRectFromShelves();
      if (rackRect == null) {
        throw 'No shelf markers detected yet — point the camera at the shelf labels (e.g. A1, A2...).';
      }

      // 3) Detections as typed lists
      final shelfDetections = _shelfCodes
          .map((v) => DetectionBox(symbology: 'barcode', value: v))
          .toList();
      final qrDetections = _parcelPayloads
          .map((v) => DetectionBox(symbology: 'qr', value: v))
          .toList();

      // 4) Geometry-based assignment to shelf bands
      final assigns = _assignByGeometry(
        qrValues: _parcelPayloads,
        qrCenters: _qrCenters,
        meta: widget.rackMeta,
        rackRect: rackRect,
      );

      // 5) Save
      final scanId = await store.saveScanResult(
        layoutId: widget.layoutId,
        rackObjectId: widget.rackObjectId,
        rackLetter: widget.rackMeta.prefix ?? widget.rackMeta.rackId,
        bands: bands,
        barcodes: shelfDetections,
        qrs: qrDetections,
        assignments: assigns,
        updateCurrentState: true,
        extraContext: {
          'parcelShop': widget.parcelShopName,
          if (widget.rackLetterBias != null) 'bias': widget.rackLetterBias,
          'assignedBy': 'image_y_banding',
        },
      );

      if (!mounted) return;
      Navigator.of(context).pop(
        LiveScanSavedResult(
          scanId: scanId,
          shelvesDetected: _shelfCodes.length,
          parcelsDetected: _parcelPayloads.length,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Save failed: $e')));
    }
  }

  // --------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final rackScan = ref.watch(rackScanProvider);
    final rackScanCtrl = ref.read(rackScanProvider.notifier);

    final shelfCount = _shelfCodes.length;
    final parcelCount = _parcelPayloads.length;

    final subtitle = (widget.rackLetterBias?.isNotEmpty ?? false)
        ? 'Rack: ${widget.rackLetterBias}'
        : null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.parcelShopName),
        centerTitle: true,
        bottom: subtitle == null
            ? null
            : PreferredSize(
                preferredSize: const Size.fromHeight(20),
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(
                    subtitle,
                    style: const TextStyle(color: Colors.white70, fontSize: 12),
                  ),
                ),
              ),
        actions: [
          IconButton(
            tooltip: 'Torch',
            icon: const Icon(Icons.flashlight_on),
            onPressed: _toggleTorch,
          ),
          IconButton(
            tooltip: 'Front/Back',
            icon: const Icon(Icons.cameraswitch),
            onPressed: _switchCamera,
          ),
        ],
      ),
      body: Stack(
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),

          // HUD
          Positioned(
            top: 12,
            left: 12,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black54,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                child: DefaultTextStyle(
                  style: const TextStyle(color: Colors.white),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Shelves seen: $shelfCount'),
                      Text('Parcels seen: $parcelCount'),
                      if (_shelfCodes.isNotEmpty)
                        Text(
                          'Last shelf: ${_shelfCodes.last}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      if (_parcelPayloads.isNotEmpty)
                        Text(
                          'Last parcel: ${_parcelPayloads.last}',
                          overflow: TextOverflow.ellipsis,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),

          if (_isSaving)
            Positioned.fill(
              child: Container(
                color: Colors.black45,
                child: const Center(child: CircularProgressIndicator()),
              ),
            ),
        ],
      ),

      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _isSaving
                      ? null
                      : () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                  label: const Text('Cancel'),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: ElevatedButton.icon(
                  onPressed: rackScan.isSaving
                      ? null
                      : () async {
                          // 1) Build shelf bands from meta (A1..A{N}, honoring topToBottom)
                          final bands = bandsFromMeta(widget.rackMeta);

                          // 2) Estimate rack rect (image space) from shelf label detections
                          final rackRect = _estimateRackRectFromShelves();
                          if (rackRect == null) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                  'No shelf markers detected yet — point the camera at the shelf labels (e.g. A1, A2...).',
                                ),
                              ),
                            );
                            return;
                          }

                          final shelfDetections = _shelfCodes
                              .map(
                                (v) => DetectionBox(
                                  symbology: 'barcode',
                                  value: v,
                                ),
                              )
                              .toList();
                          final qrDetections = _parcelPayloads
                              .map(
                                (v) => DetectionBox(symbology: 'qr', value: v),
                              )
                              .toList();

                        final assigns = _assignByGeometry(
                          qrValues: _parcelPayloads,
                          qrCenters: _qrCenters,
                          meta: widget.rackMeta,
                          rackRect: rackRect,
                        );

                        try {
                          await rackScanCtrl.saveScan(
                            layoutId: widget.layoutId,
                            rackObjectId: widget.rackObjectId,
                            rackMeta: widget.rackMeta,
                            shelfCodes: _shelfCodes.toList(),
                            parcelCodes: _parcelPayloads.toList(),
                            shelfDetections: shelfDetections,
                            qrDetections: qrDetections,
                            assigns: assigns,
                            rackLetterBias: widget.rackLetterBias,
                          );
                        } catch (e, st) {
                          debugPrint('Save scan failed: $e\n$st');
                          if (mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Save failed: $e'),
                                backgroundColor: Colors.redAccent,
                              ),
                            );
                          }
                          return;
                        }

                        if (!mounted) return;
                        if (rackScan.error != null) {
                          debugPrint('Rack scan error: ${rackScan.error}');
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Save failed: ${rackScan.error}')),
                          );
                          return;
                        }
                        Navigator.of(context).pop(
                          LiveScanSavedResult(
                            scanId: rackScan.savedScanId ?? '',
                            shelvesDetected: _shelfCodes.length,
                            parcelsDetected: _parcelPayloads.length,
                          ),
                        );
                        },
                  icon: const Icon(Icons.save),
                  label: const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
