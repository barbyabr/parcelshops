import 'dart:math' as math;
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:slam_test/src/core/data/firestore_paths.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';

extension _MatrixHelpers on List<double> {
  double get tx => this[12];
  double get ty => this[13];
  double get tz => this[14];
}

/// Firestore access for rack metadata + object splitting.
class RacksStore {
  final FirebaseFirestore _db;
  final String? currentUserId;
  RacksStore(this._db, {this.currentUserId});

  // ----------------------------
  // Rack meta (subcollection)
  // ----------------------------

  DocumentReference<Map<String, dynamic>> _rackDoc(
    String layoutId,
    String objectId,
  ) => _db
      .collection(FirestoreCollections.layouts)
      .doc(layoutId)
      .collection(FirestoreCollections.racks)
      .doc(objectId);

  /// Create/Update rack metadata for a scanned object (objectId == the object's id).
  Future<void> upsert({
    required String layoutId,
    required String objectId,
    required RackMeta meta,
  }) async {
    if (currentUserId == null) {
      throw StateError('User not authenticated for rack update.');
    }
    await _rackDoc(layoutId, objectId).set({
      ...meta.toMap(),
      LayoutFields.updatedAt: FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  /// Delete rack metadata document.
  Future<void> delete({
    required String layoutId,
    required String objectId,
  }) async {
    if (currentUserId == null) {
      throw StateError('User not authenticated for rack delete.');
    }
    await _rackDoc(layoutId, objectId).delete();
  }

  /// Live map of {objectId -> RackMeta}.
  Stream<Map<String, RackMeta>> watch(String layoutId) {
    return _db
        .collection(FirestoreCollections.layouts)
        .doc(layoutId)
        .collection(FirestoreCollections.racks)
        .snapshots()
        .map((snap) {
          final out = <String, RackMeta>{};
          for (final d in snap.docs) {
            out[d.id] = RackMeta.fromMap(d.data());
          }
          return out;
        });
  }

  // ------------------------------------------------------------
  // SPLITTER #1 (RECOMMENDED for your current schema):
  // Layout document keeps an `objects` ARRAY with geometry.
  // ------------------------------------------------------------

  /// Split a rack that is stored as a **map inside layout.objects (array)**.
  ///
  /// - [objectId] can be `id` or `manualId` of the entry inside the array.
  /// - [splitLocalX] is in meters in rack-local X where -W/2 = left, +W/2 = right.
  /// - If [cloneRackMeta] is true, duplicate rack meta from
  ///   `layouts/{layoutId}/racks/{oldId}` to new docs keyed by the new object ids,
  ///   suffixing rackId with "-L" and "-R".

  Future<void> splitEmptyRackByLocalXInLayoutArray({
    required String layoutId,
    required String objectId,
    required double splitLocalX,
    bool cloneRackMeta = true,
  }) async {
    final layoutRef = _db
        .collection(FirestoreCollections.layouts)
        .doc(layoutId);

    await _db.runTransaction((tx) async {
      // READS
      final layoutSnap = await tx.get(layoutRef);
      if (!layoutSnap.exists) throw Exception('Layout not found: $layoutId');
      if (currentUserId == null) {
        throw StateError('User not authenticated for rack split.');
      }

      final layout = layoutSnap.data() as Map<String, dynamic>;
      final ownerId = layout[LayoutFields.userId] as String?;
      if (ownerId != null && ownerId != currentUserId) {
        throw StateError('You cannot modify another user\'s layout.');
      }
      final List objects = List.from(layout[LayoutFields.objects] ?? const []);

      final idx = objects.indexWhere((e) {
        final m = e as Map<String, dynamic>;
        return m[ObjectFields.id] == objectId ||
            (m[ObjectFields.manualId] == objectId);
      });
      if (idx < 0) {
        throw Exception('Object not found in layout.objects for "$objectId"');
      }

      final src = Map<String, dynamic>.from(objects[idx]);
      final List parcelIds = List.from(src[ObjectFields.parcelIds] ?? const []);
      if (parcelIds.isNotEmpty) throw Exception('Rack is not empty');

      final dims = Map<String, dynamic>.from(
        src[ObjectFields.dimensions] as Map,
      );
      final double width = (dims[ObjectFields.width] as num).toDouble();
      final double length = (dims[ObjectFields.length] as num).toDouble();
      final double height = (dims[ObjectFields.height] as num).toDouble();

      final List<double> m = (src[ObjectFields.transformMatrix] as List)
          .map<double>((e) => (e as num).toDouble())
          .toList();
      if (m.length != 16) {
        throw Exception('transformMatrix must have 16 elements');
      }

      Map<String, dynamic>? oldRackMeta;
      final racksCol = layoutRef.collection(FirestoreCollections.racks);
      if (cloneRackMeta) {
        final oldMetaSnap = await tx.get(
          racksCol.doc(src[ObjectFields.id] as String),
        );
        if (oldMetaSnap.exists) {
          oldRackMeta = Map<String, dynamic>.from(oldMetaSnap.data()!);
        }
      }

      // COMPUTE
      final double s = splitLocalX.clamp(-width / 2.0, width / 2.0);
      final double wA = (s + width / 2.0);
      final double wB = (width / 2.0 - s);
      if (wA < 0.02 || wB < 0.02) throw Exception('Split too close to an edge');

      final double xA = (-width / 2.0 + s) / 2.0;
      final double xB = (s + width / 2.0) / 2.0;

      final double yaw = math.atan2(m[8], m[0]);
      final double cosA = math.cos(yaw);
      final double sinA = math.sin(yaw);

      final double worldAx = m[12] + (xA * cosA + 0.0 * -sinA);
      final double worldAz = m[14] + (xA * sinA + 0.0 * cosA);
      final double worldBx = m[12] + (xB * cosA + 0.0 * -sinA);
      final double worldBz = m[14] + (xB * sinA + 0.0 * cosA);

      List<double> withTranslation(
        List<double> src,
        double x,
        double y,
        double z,
      ) {
        final out = List<double>.from(src);
        out[12] = x;
        out[13] = y;
        out[14] = z;
        return out;
      }

      // ✅ timestamps: use client timestamp inside arrays; server timestamp for doc fields
      final Timestamp localNow = Timestamp.now();
      final FieldValue serverNow = FieldValue.serverTimestamp();

      final String idA = _db.collection('_autokey').doc().id;
      final String idB = _db.collection('_autokey').doc().id;

      Map<String, dynamic> baseFrom(Map<String, dynamic> s) {
        final out = Map<String, dynamic>.from(s);
        out[ObjectFields.parcelIds] = <dynamic>[];
        return out;
      }

      final childA = {
        ...baseFrom(src),
        ObjectFields.id: idA,
        ObjectFields.dimensions: {
          ObjectFields.width: wA,
          ObjectFields.length: length,
          ObjectFields.height: height,
        },
        ObjectFields.transformMatrix: withTranslation(
          m,
          worldAx,
          m[13],
          worldAz,
        ),
        LayoutFields.createdAt: localNow, // client ts (array-safe)
        LayoutFields.updatedAt: localNow, // client ts (array-safe)
      };

      final childB = {
        ...baseFrom(src),
        ObjectFields.id: idB,
        ObjectFields.dimensions: {
          ObjectFields.width: wB,
          ObjectFields.length: length,
          ObjectFields.height: height,
        },
        ObjectFields.transformMatrix: withTranslation(
          m,
          worldBx,
          m[13],
          worldBz,
        ),
        LayoutFields.createdAt: localNow, // client ts (array-safe)
        LayoutFields.updatedAt: localNow, // client ts (array-safe)
      };

      final List newObjects = List.of(objects)
        ..removeAt(idx)
        ..add(childA)
        ..add(childB);

      // WRITES
      tx.update(layoutRef, {
        LayoutFields.objects: newObjects,
        LayoutFields.updatedAt: serverNow,
      });

      if (cloneRackMeta && oldRackMeta != null) {
        final metaA = Map<String, dynamic>.from(oldRackMeta);
        final metaB = Map<String, dynamic>.from(oldRackMeta);
        if (metaA['rackId'] is String) metaA['rackId'] = '${metaA['rackId']}';
        if (metaB['rackId'] is String) metaB['rackId'] = '${metaB['rackId']}';
        metaA['updatedAt'] = serverNow; // okay at doc root
        metaB['updatedAt'] = serverNow; // okay at doc root
        tx.set(racksCol.doc(idA), metaA);
        tx.set(racksCol.doc(idB), metaB);
        // optionally: tx.delete(racksCol.doc(src['id'] as String));
      }
    });
  }

  // -----------------------------------------------------------------
  // SPLITTER #2 (OPTIONAL): if you ever move objects to a subcollection
  // layouts/{layoutId}/{objectsCollection}/{docId}
  // -----------------------------------------------------------------

  Future<DocumentReference<Map<String, dynamic>>> _resolveObjectDocFlexible({
    required String layoutId,
    required String candidateId,
    String primaryCollection = FirestoreCollections.objects,
    List<String> fallbacks = const ['scanned_objects', 'items'],
  }) async {
    final candidates = <String>[primaryCollection, ...fallbacks];
    for (final colName in candidates) {
      final col = _db
          .collection(FirestoreCollections.layouts)
          .doc(layoutId)
          .collection(colName);

      // 1) direct doc id
      final directRef = col.doc(candidateId);
      final directSnap = await directRef.get();
      if (directSnap.exists) return directRef;

      // 2) by 'id'
      final q1 = await col
          .where(ObjectFields.id, isEqualTo: candidateId)
          .limit(1)
          .get();
      if (q1.docs.isNotEmpty) return q1.docs.first.reference;

      // 3) by 'manualId'
      final q2 = await col
          .where(ObjectFields.manualId, isEqualTo: candidateId)
          .limit(1)
          .get();
      if (q2.docs.isNotEmpty) return q2.docs.first.reference;
    }
    throw Exception(
      'Object not found in any known collection for id="$candidateId" (layout="$layoutId").',
    );
  }

  /// Vertical split for schemas where geometry is stored in a subcollection.
  /// (Not used by your current `objects`-array schema.)
  Future<void> splitEmptyRackByLocalX({
    required String layoutId,
    required String objectId,
    required double splitLocalX,
    String objectsCollection = FirestoreCollections.objects,
    List<String> fallbackCollections = const ['scanned_objects', 'items'],
  }) async {
    await _db.runTransaction((tx) async {
      final srcRef = await _resolveObjectDocFlexible(
        layoutId: layoutId,
        candidateId: objectId,
        primaryCollection: objectsCollection,
        fallbacks: fallbackCollections,
      );
      final srcSnap = await tx.get(srcRef);
      if (!srcSnap.exists) throw Exception('Object not found');
      if (currentUserId == null) {
        throw StateError('User not authenticated for rack split.');
      }

      // Verify ownership
      final layoutDoc = await tx.get(
        _db.collection(FirestoreCollections.layouts).doc(layoutId),
      );
      final ownerId = layoutDoc.data()?[LayoutFields.userId] as String?;
      if (ownerId != null && ownerId != currentUserId) {
        throw StateError('You cannot modify another user\'s layout.');
      }

      final data = srcSnap.data()!;
      if ((data['parcelCount'] ?? 0) != 0) {
        throw Exception('Rack is not empty (parcelCount != 0)');
      }

      final dims = Map<String, dynamic>.from(
        data[ObjectFields.dimensions] as Map,
      );
      final width = (dims[ObjectFields.width] as num).toDouble();
      final length = (dims[ObjectFields.length] as num).toDouble();
      final height = (dims[ObjectFields.height] as num).toDouble();

      final m = (data[ObjectFields.transformMatrix] as List)
          .map((e) => (e as num).toDouble())
          .toList();
      if (m.length != 16) throw Exception('transformMatrix must be length 16');

      final s = splitLocalX.clamp(-width / 2.0, width / 2.0);
      final wA = (s + width / 2.0);
      final wB = (width / 2.0 - s);
      if (wA < 0.02 || wB < 0.02) throw Exception('Split too close to an edge');

      final xA = (-width / 2.0 + s) / 2.0;
      final xB = (s + width / 2.0) / 2.0;

      final yaw = math.atan2(m[8], m[0]);
      final cosA = math.cos(yaw);
      final sinA = math.sin(yaw);

      final worldAx = m[12] + (xA * cosA + 0.0 * -sinA);
      final worldAz = m[14] + (xA * sinA + 0.0 * cosA);
      final worldBx = m[12] + (xB * cosA + 0.0 * -sinA);
      final worldBz = m[14] + (xB * sinA + 0.0 * cosA);

      List<double> withTranslation(
        List<double> src,
        double x,
        double y,
        double z,
      ) {
        final out = List<double>.from(src);
        out[12] = x;
        out[13] = y;
        out[14] = z;
        return out;
      }

      final col = srcRef.parent;
      final aRef = col.doc();
      final bRef = col.doc();
      final now = FieldValue.serverTimestamp();

      final base = Map<String, dynamic>.from(data)
        ..remove('id')
        ..remove('isArchived')
        ..remove('splitChildren')
        ..remove('splitFrom')
        ..remove('createdAt')
        ..remove('updatedAt');

      final dimsA = {'width': wA, 'length': length, 'height': height};
      final dimsB = {'width': wB, 'length': length, 'height': height};

      tx.set(aRef, {
        ...base,
        ObjectFields.dimensions: dimsA,
        ObjectFields.transformMatrix: withTranslation(
          m,
          worldAx,
          m[13],
          worldAz,
        ),
        'splitFrom': srcRef.id,
        LayoutFields.createdAt: now,
        LayoutFields.updatedAt: now,
      });

      tx.set(bRef, {
        ...base,
        ObjectFields.dimensions: dimsB,
        ObjectFields.transformMatrix: withTranslation(
          m,
          worldBx,
          m[13],
          worldBz,
        ),
        'splitFrom': srcRef.id,
        LayoutFields.createdAt: now,
        LayoutFields.updatedAt: now,
      });

      tx.update(srcRef, {
        'isArchived': true,
        'splitChildren': [aRef.id, bRef.id],
        LayoutFields.updatedAt: now,
      });
    });
  }
}
