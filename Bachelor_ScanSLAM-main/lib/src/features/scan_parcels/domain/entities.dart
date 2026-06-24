// lib/src/features/shelf_assign/domain/entities.dart
import 'dart:ui';

final RegExp shelfCodeRe = RegExp(
  r'^\s*([A-Z])\s*[-_ ]?\s*(\d{1,2})\s*$',
  caseSensitive: false,
);

bool isShelfCode(String v) => shelfCodeRe.hasMatch(v);

class ShelfMarker {
  final String prefix; // e.g. 'A'
  final int shelf; // e.g. 1..n
  final Offset px; // image-space center (pixels)
  ShelfMarker({required this.prefix, required this.shelf, required this.px});
}

ShelfMarker? tryParseShelfMarker(String raw, Rect? box) {
  if (box == null) return null;
  final m = shelfCodeRe.firstMatch(raw);
  if (m == null) return null;
  final prefix = m.group(1)!.toUpperCase();
  final shelf = int.parse(m.group(2)!);
  return ShelfMarker(prefix: prefix, shelf: shelf, px: box.center);
}

class ShelfBand {
  final int shelf; // 1..n
  final double vCenter; // 0..1 along rack vertical axis (top..bottom)
  final double vTop; // 0..1 band start
  final double vBottom; // 0..1 band end
  const ShelfBand({
    required this.shelf,
    required this.vCenter,
    required this.vTop,
    required this.vBottom,
  });
}

class Assignment {
  final String code; // parcel QR/barcode text
  final int shelf; // shelf number (from markers)
  const Assignment({required this.code, required this.shelf});
}

class DetectionBox {
  final String raw;
  final Rect box; // image-space bounding box (pixels)
  const DetectionBox({required this.raw, required this.box});
}

class DetectionInput {
  final Size imageSize; // size of captured image
  final List<DetectionBox> barcodes; // ML Kit barcodes (includes shelf markers)
  final List<DetectionBox> qrs; // ML Kit QR codes for parcels (optional)
  final Offset tl, tr, br, bl; // user-dragged rack corners in image px
  final String? rackMetaId; // e.g. "A12" to hint 'A'
  const DetectionInput({
    required this.imageSize,
    required this.barcodes,
    required this.qrs,
    required this.tl,
    required this.tr,
    required this.br,
    required this.bl,
    this.rackMetaId,
  });
}
