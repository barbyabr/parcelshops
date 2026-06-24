import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/features/layout_viewer/data/rack_store.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/room_shell_models.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';

/// Stream of layout objects (ScannedObject) for a given layout.
/// Ensures the ParcelShopManager is initialized with the current user.
final layoutObjectsProvider =
    StreamProvider.family<List<ScannedObject>, String>((ref, layoutId) async* {
      final authController = ref.read(authControllerProvider);
      final user = await authController.ensureSignedIn();
      final manager = ref.read(parcelShopManagerProvider);
      await manager.initialize(providedUserId: user.uid);
      yield* manager.getLayoutStream(layoutId);
    });

/// Stream of rack metadata for a given layout.
/// Uses the current user to satisfy owner checks in the store.
final rackMetasProvider = StreamProvider.family<Map<String, RackMeta>, String>((
  ref,
  layoutId,
) {
  final authController = ref.read(authControllerProvider);
  final firestore = ref.read(firebaseFirestoreProvider);

  // Ensure auth first, then stream rack metas.
  return authController.ensureSignedIn().asStream().asyncExpand((user) {
    final store = RacksStore(firestore, currentUserId: user.uid);
    return store.watch(layoutId);
  });
});

/// Stream of structural shell (walls/floors) for a given layout.
final layoutShellProvider = StreamProvider.family<RoomShell, String>((
  ref,
  layoutId,
) async* {
  final authController = ref.read(authControllerProvider);
  final manager = ref.read(parcelShopManagerProvider);
  final user = await authController.ensureSignedIn();
  await manager.initialize(providedUserId: user.uid);
  yield* manager.getShellStream(layoutId);
});
