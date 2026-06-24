import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/legacy.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/room_shell_models.dart';

/// Simple state for scan flow.
class ScanState {
  const ScanState({
    this.isBusy = false,
    this.status,
    this.error,
    this.savedLayoutId,
    this.objectsCount = 0,
  });

  final bool isBusy;
  final String? status;
  final String? error;
  final String? savedLayoutId;
  final int objectsCount;

  ScanState copyWith({
    bool? isBusy,
    String? status,
    String? error,
    String? savedLayoutId,
    int? objectsCount,
  }) => ScanState(
    isBusy: isBusy ?? this.isBusy,
    status: status ?? this.status,
    error: error,
    savedLayoutId: savedLayoutId ?? this.savedLayoutId,
    objectsCount: objectsCount ?? this.objectsCount,
  );
}

class ScanNotifier extends StateNotifier<ScanState> {
  ScanNotifier(this.ref) : super(const ScanState());
  final Ref ref;

  Future<void> startScan({required String layoutName}) async {
    if (layoutName.trim().isEmpty) {
      state = state.copyWith(error: 'Please enter a layout name.');
      return;
    }

    final auth = ref.read(authControllerProvider);
    final manager = ref.read(parcelShopManagerProvider);
    state = state.copyWith(
      isBusy: true,
      status: 'Preparing scanner',
      error: null,
    );
    try {
      final user = await auth.ensureSignedIn();
      await manager.initialize(providedUserId: user.uid);

      state = state.copyWith(status: 'Scanning room…');
      final result = await manager.startScanAndGetData();
      if (result == null) {
        state = state.copyWith(
          isBusy: false,
          status: null,
          error: 'Scan cancelled or insufficient data.',
        );
        return;
      }

      final objects = result.objects;

      if (objects.isEmpty && result.walls.isEmpty && result.floors.isEmpty) {
        state = state.copyWith(
          isBusy: false,
          status: null,
          error: 'No geometry detected in scan.',
        );
        return;
      }

      // Soft check: if no usable floor polygon, warn but continue to save so user isn't blocked.
      bool hasUsableFloor = false;
      for (final f in result.floors) {
        if (_floorArea(f) > 1e-4) {
          hasUsableFloor = true;
          break;
        }
      }
      if (!hasUsableFloor) {
        state = state.copyWith(
          status:
              'Floor outline incomplete. Continuing upload; consider rescanning for better floor capture.',
        );
      }

      state = state.copyWith(
        status: 'Uploading model…',
        objectsCount: objects.length,
      );
      final savedId = await manager.saveFullLayout(
        layoutName: layoutName.trim(),
        objects: objects,
        walls: result.walls,
        floors: result.floors,
        localFilePath: result.usdzPath,
      );

      state = state.copyWith(
        isBusy: false,
        status: 'Saved layout',
        savedLayoutId: savedId,
        error: null,
      );
    } on PlatformException catch (e) {
      state = state.copyWith(isBusy: false, error: 'Scan error: ${e.message}');
    } on StateError catch (e) {
      state = state.copyWith(
        isBusy: false,
        error: e.message ?? 'RoomPlan not supported on this device.',
      );
    } on FirebaseException catch (e) {
      state = state.copyWith(
        isBusy: false,
        error: 'Upload failed (${e.code}).',
      );
    } catch (e) {
      state = state.copyWith(
        isBusy: false,
        error: 'Unexpected error. Please try again.',
      );
    }
  }
}

final scanProvider = StateNotifierProvider<ScanNotifier, ScanState>(
  (ref) => ScanNotifier(ref),
);

double _floorArea(FloorPolygon f) {
  final pts = f.points;
  if (pts.length < 3) return 0.0;
  double sum = 0.0;
  for (var i = 0; i < pts.length; i++) {
    final p1 = pts[i];
    final p2 = pts[(i + 1) % pts.length];
    sum += (p1.x * p2.z) - (p2.x * p1.z);
  }
  return sum.abs() / 2.0;
}
