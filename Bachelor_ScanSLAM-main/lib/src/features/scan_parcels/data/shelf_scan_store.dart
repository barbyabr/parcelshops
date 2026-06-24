// lib/src/features/shelf_assign/data/shelf_scan_store.dart
import 'package:cloud_firestore/cloud_firestore.dart';

// RackMeta
import 'package:slam_test/src/features/scan_parcels/domain/shelf_types.dart'; // ShelfBand, Assignment, DetectionBox

class ShelfScanStore {
  final FirebaseFirestore _db;
  ShelfScanStore(this._db);

  CollectionReference<Map<String, dynamic>> _layouts() =>
      _db.collection('layouts');

  Future<String> saveScanResult({
    required String layoutId,
    required String rackObjectId,
    required String rackLetter,
    required List<ShelfBand> bands,
    required List<DetectionBox> barcodes, // shelf markers like A1, B2...
    required List<DetectionBox> qrs, // parcel codes
    required List<Assignment> assignments, // QR -> shelf mapping
    bool updateCurrentState = true,
    Map<String, Object?> extraContext = const {},
  }) async {
    final rackRef = _layouts()
        .doc(layoutId)
        .collection('racks')
        .doc(rackObjectId);

    final scansCol = rackRef.collection('scans');
    final newScanRef = scansCol.doc(); // auto id

    final shelfCodes = barcodes.map((b) => b.value).toList(growable: false);
    final parcelCodes = qrs.map((b) => b.value).toList(growable: false);

    final bandsJson = bands.map(_bandToMap).toList(growable: false);
    final assignsJson = assignments.map(_assignToMap).toList(growable: false);

    final scanDoc = <String, Object?>{
      'rackLetter': rackLetter,
      'counts': {'shelves': shelfCodes.length, 'parcels': parcelCodes.length},
      'shelfCodes': shelfCodes,
      'parcels': parcelCodes,
      'bands': bandsJson, // index + shelfId only (no geometry)
      'assignments': assignsJson,
      'context': {
        ...extraContext,
        'sdk': 'flutter',
        'module': 'live_rack_scan',
      },
      'createdAt': FieldValue.serverTimestamp(),
    };

    final batch = _db.batch();
    batch.set(newScanRef, scanDoc);

    if (updateCurrentState) {
      final currentRef = rackRef.collection('state').doc('current');
      final currentDoc = <String, Object?>{
        'lastScanId': newScanRef.id,
        'lastScanAt': FieldValue.serverTimestamp(),
        'rackLetter': rackLetter,
        'shelfCodes': shelfCodes,
        'parcels': parcelCodes,
        'bands': bandsJson,
        'byShelf': _groupParcelsByShelf(assignments),
      };
      batch.set(currentRef, currentDoc, SetOptions(merge: true));
    }

    await batch.commit();
    return newScanRef.id;
  }

  // --- Serialization helpers (compatible with simple ShelfBand) ---

  Map<String, Object?> _bandToMap(ShelfBand b) => {
    'index': b.index, // 0-based index
    'shelfId': b.shelfId, // e.g. "A1"
    // add geometry later if your model has it (see note below)
  };

  Map<String, Object?> _assignToMap(Assignment a) => {
    'parcelQr': a.parcelQr,
    'shelfId': a.shelfId,
    'shelfIndex': a.shelfIndex,
    'confidence': a.confidence,
  };

  Map<String, Object?> _groupParcelsByShelf(List<Assignment> assigns) {
    final map = <String, List<String>>{};
    for (final a in assigns) {
      (map[a.shelfId] ??= <String>[]).add(a.parcelQr);
    }
    return map.map((k, v) => MapEntry(k, v as Object));
  }
}
