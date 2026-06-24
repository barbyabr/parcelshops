import 'dart:io';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/services.dart';

import 'package:slam_test/src/core/data/firestore_paths.dart';
import 'package:slam_test/src/core/logging/app_logger.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/room_shell_models.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/sources/room_scanner_platform.dart';

/// Handles saving layouts and scanning bridge calls. Requires a signed-in user.
class ParcelShopManager {
  ParcelShopManager({
    required FirebaseFirestore firestore,
    required FirebaseStorage storage,
    required AppLogger logger,
    String? userId,
    this.allowDevFallbackUser = false,
    this.devFallbackUserId = 'dev_local_user',
    RoomPlanScanner? roomPlanScanner,
  }) : _firestore = firestore,
       _storage = storage,
       _logger = logger,
       _roomPlanScanner = roomPlanScanner ?? RoomPlanScanner(),
       userId = userId;

  final FirebaseFirestore _firestore;
  final FirebaseStorage _storage;
  final AppLogger _logger;
  final RoomPlanScanner _roomPlanScanner;
  String? userId;
  final bool allowDevFallbackUser;
  final String devFallbackUserId;

  String _requireUserId() {
    final id = userId;
    if (id == null || id.isEmpty) {
      throw StateError(
        'User not authenticated. Call initialize() with a user.',
      );
    }
    return id;
  }

  /// Set the current user (required). For dev, a fallback can be allowed explicitly.
  Future<void> initialize({String? providedUserId}) async {
    if (providedUserId != null && providedUserId.isNotEmpty) {
      userId = providedUserId;
    } else if (userId == null && allowDevFallbackUser) {
      userId = devFallbackUserId;
    }
    if (userId == null) {
      throw StateError('User not authenticated. Pass a userId to initialize.');
    }
    _logger.info('ParcelShopManager initialized', data: {'userId': userId});
  }

  Future<RoomScanResult?> startScanAndGetData() async {
    try {
      final result = await _roomPlanScanner.scan();
      if (result == null) return null;
      final isEmpty =
          result.objects.isEmpty && result.walls.isEmpty && result.floors.isEmpty;
      if (isEmpty || result.usdzPath.isEmpty) return null;
      return result;
    } on PlatformException catch (e, st) {
      _logger.error(
        'Platform error during startScanAndGetData',
        error: e,
        stackTrace: st,
      );
      rethrow;
    } on StateError catch (e, st) {
      _logger.error(
        'RoomPlan not supported or unavailable',
        error: e,
        stackTrace: st,
      );
      rethrow;
    } catch (e, st) {
      _logger.error(
        'Unexpected error during RoomPlan scan',
        error: e,
        stackTrace: st,
      );
      rethrow;
    }
  }

  Future<String> saveFullLayout({
    required String layoutName,
    required List<ScannedObject> objects,
    required List<WallSegment> walls,
    required List<FloorPolygon> floors,
    required String localFilePath,
  }) async {
    final uid = _requireUserId();

    _logger.info('Uploading layout file', data: {'path': localFilePath});
    final file = File(localFilePath);
    if (!await file.exists()) {
      throw Exception('Local USDZ file not found.');
    }
    if (!localFilePath.toLowerCase().endsWith('.usdz')) {
      throw Exception('Only USDZ models are supported.');
    }
    const maxUsdzBytes = 100 * 1024 * 1024; // 100 MB safety cap
    final fileSize = await file.length();
    if (fileSize > maxUsdzBytes) {
      throw Exception('USDZ file too large (max 100 MB).');
    }

    final fileName = 'layout_${DateTime.now().millisecondsSinceEpoch}.usdz';
    final storagePath = '${FirestoreCollections.layouts}/$uid/$fileName';
    _logger.info('Target Storage Path', data: {'path': storagePath});
    final storageRef = _storage.ref().child(storagePath);
    bool uploaded = false;

    try {
      final uploadTask = storageRef.putFile(file);

      uploadTask.snapshotEvents.listen((TaskSnapshot snapshot) {
        final pct = snapshot.bytesTransferred / snapshot.totalBytes * 100;
        _logger.info('Upload progress', data: {'percent': pct});
      });

      await uploadTask;
      final String downloadUrl = await storageRef.getDownloadURL();
      uploaded = true;
      _logger.info('Download URL acquired', data: {'url': downloadUrl});

      final objectsAsJson = objects.map((obj) => obj.toJson()).toList();
      final wallsAsJson = walls.map((w) => w.toJson()).toList();
      final floorsAsJson = floors.map((f) => f.toJson()).toList();
      final docRef = await _firestore
          .collection(FirestoreCollections.layouts)
          .add({
            LayoutFields.userId: uid,
            LayoutFields.name: layoutName,
            LayoutFields.createdAt: FieldValue.serverTimestamp(),
            LayoutFields.usdzModelUrl: downloadUrl,
            LayoutFields.objects: objectsAsJson,
            LayoutFields.walls: wallsAsJson,
            LayoutFields.floors: floorsAsJson,
          });
      _logger.info('Layout saved', data: {'docId': docRef.id});

      await file.delete();
      _logger.info('Temporary file deleted', data: {'path': localFilePath});

      return docRef.id;
    } on FirebaseException catch (e, st) {
      _logger.error(
        'Firebase error during upload/getURL',
        error: e,
        stackTrace: st,
      );
      if (uploaded) {
        try {
          await storageRef.delete();
          _logger.info('Cleaned up uploaded file after failure');
        } catch (_) {}
      }
      rethrow;
    } catch (e, st) {
      _logger.error(
        'Unexpected error in saveFullLayout',
        error: e,
        stackTrace: st,
      );
      if (uploaded) {
        try {
          await storageRef.delete();
          _logger.info('Cleaned up uploaded file after failure');
        } catch (_) {}
      }
      rethrow;
    }
  }

  Stream<List<ScannedObject>> getLayoutStream(String layoutId) {
    _requireUserId(); // ensure caller has user
    final docRef = _firestore
        .collection(FirestoreCollections.layouts)
        .doc(layoutId);
    return docRef.snapshots().map((snapshot) {
      if (!snapshot.exists) {
        return [];
      }
      final data = snapshot.data() as Map<String, dynamic>;
      final List<dynamic> objectsList = data[LayoutFields.objects] ?? [];
      return objectsList
          .map((objJson) => ScannedObject.fromJson(objJson))
          .toList();
    });
  }

  Stream<RoomShell> getShellStream(String layoutId) {
    _requireUserId();
    final docRef = _firestore
        .collection(FirestoreCollections.layouts)
        .doc(layoutId);
    return docRef.snapshots().map((snapshot) {
      if (!snapshot.exists) return RoomShell.empty;
      final data = snapshot.data() as Map<String, dynamic>;
      final wallsRaw = (data[LayoutFields.walls] as List?) ?? const [];
      final floorsRaw = (data[LayoutFields.floors] as List?) ?? const [];

      final walls = wallsRaw
          .whereType<Map<String, dynamic>>()
          .map(WallSegment.fromJson)
          .toList();
      final floors = floorsRaw
          .whereType<Map<String, dynamic>>()
          .map(FloorPolygon.fromJson)
          .toList();
      return RoomShell(walls: walls, floors: floors);
    });
  }

  Future<Map<String, String>> getAllLayouts() async {
    _requireUserId(); // ensure signed-in, but fetch all layouts
    final querySnapshot = await _firestore
        .collection(FirestoreCollections.layouts)
        .orderBy(LayoutFields.createdAt, descending: true)
        .get();
    final layouts = <String, String>{};
    for (var doc in querySnapshot.docs) {
      layouts[doc.id] =
          doc.data()[LayoutFields.name] as String? ?? 'Unnamed Layout';
    }
    return layouts;
  }

  Future<void> updateObjectInLayout(
    String layoutId,
    ScannedObject oldObject,
    ScannedObject newObject,
  ) async {
    _requireUserId();
    final docRef = _firestore
        .collection(FirestoreCollections.layouts)
        .doc(layoutId);
    final oldObjectAsJson = oldObject.toJson();
    final newObjectAsJson = newObject.toJson();
    await _firestore.runTransaction((transaction) async {
      transaction.update(docRef, {
        LayoutFields.objects: FieldValue.arrayRemove([oldObjectAsJson]),
      });
      transaction.update(docRef, {
        LayoutFields.objects: FieldValue.arrayUnion([newObjectAsJson]),
      });
    });
    _logger.info(
      'Object updated in layout',
      data: {'layoutId': layoutId, 'objectId': newObject.id},
    );
  }
}
