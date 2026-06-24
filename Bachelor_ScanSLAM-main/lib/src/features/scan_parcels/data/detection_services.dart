// lib/src/features/shelf_assign/data/detections_service.dart
import 'dart:ui';

import 'package:slam_test/src/features/scan_parcels/domain/entities.dart';

/// Replace this with a real ML Kit implementation later.
/// For now, we expose a fake response so the screen compiles and runs.
class DetectionsService {
  Future<List<DetectionBox>> detectBarcodesFromImage(
    /* File or XFile img */
  ) async {
    // TODO: integrate google_mlkit_barcode_scanning
    return const [];
  }

  Future<List<DetectionBox>> detectQrsFromImage(/* File or XFile img */) async {
    // TODO: integrate QR if needed; can be merged with barcodes list
    return const [];
  }

  /// Handy generator for a demo without ML:
  /// Produces A1/A2/A3 as shelf markers and some parcels between them.
  List<DetectionBox> fakeShelfMarkers(Size imageSize) {
    final w = imageSize.width, h = imageSize.height;
    return [
      DetectionBox(
        raw: 'A1',
        box: Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.20),
          width: 40,
          height: 24,
        ),
      ),
      DetectionBox(
        raw: 'A2',
        box: Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.50),
          width: 40,
          height: 24,
        ),
      ),
      DetectionBox(
        raw: 'A3',
        box: Rect.fromCenter(
          center: Offset(w * 0.5, h * 0.80),
          width: 40,
          height: 24,
        ),
      ),
    ];
  }

  List<DetectionBox> fakeParcels(Size imageSize) {
    final w = imageSize.width, h = imageSize.height;
    return [
      DetectionBox(
        raw: 'PKG-001',
        box: Rect.fromCenter(
          center: Offset(w * 0.6, h * 0.18),
          width: 60,
          height: 36,
        ),
      ),
      DetectionBox(
        raw: 'PKG-002',
        box: Rect.fromCenter(
          center: Offset(w * 0.4, h * 0.52),
          width: 60,
          height: 36,
        ),
      ),
      DetectionBox(
        raw: 'PKG-003',
        box: Rect.fromCenter(
          center: Offset(w * 0.6, h * 0.78),
          width: 60,
          height: 36,
        ),
      ),
    ];
  }
}
