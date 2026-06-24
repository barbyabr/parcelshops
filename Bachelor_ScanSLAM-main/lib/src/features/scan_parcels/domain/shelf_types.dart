import 'package:flutter/foundation.dart';

/// A detected code (either shelf marker barcode or parcel QR).
@immutable
class DetectionBox {
  final String symbology; // "barcode" or "qr"
  final String value; // decoded payload
  final double x, y, w, h; // optional normalized bbox [0..1]

  const DetectionBox({
    required this.symbology,
    required this.value,
    this.x = 0,
    this.y = 0,
    this.w = 0,
    this.h = 0,
  });

  Map<String, dynamic> toMap() => {
    'symbology': symbology,
    'value': value,
    'bbox': {'x': x, 'y': y, 'w': w, 'h': h},
  };
}

/// A visual shelf band in front-view coordinates (top..bottom).
@immutable
class ShelfBand {
  final int index; // 0..N-1 (top=0 if meta.topToBottom==true)
  final String shelfId; // e.g. "A3"
  final double topFrac; // 0..1 position within rack height
  final double bottomFrac; // 0..1

  const ShelfBand({
    required this.index,
    required this.shelfId,
    required this.topFrac,
    required this.bottomFrac,
  });

  Map<String, dynamic> toMap() => {
    'index': index,
    'shelfId': shelfId,
    'topFrac': topFrac,
    'bottomFrac': bottomFrac,
  };
}

/// A final assignment from a detected parcel QR to a shelf band.
@immutable
class Assignment {
  final String parcelQr; // use QR content as id
  final String shelfId; // "A3"
  final int shelfIndex; // 0..N-1
  final double confidence; // 0..1

  const Assignment({
    required this.parcelQr,
    required this.shelfId,
    required this.shelfIndex,
    this.confidence = 1.0,
  });

  Map<String, dynamic> toMap() => {
    'parcelQr': parcelQr,
    'shelfId': shelfId,
    'shelfIndex': shelfIndex,
    'confidence': confidence,
  };
}
