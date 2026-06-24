import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/features/layout_viewer/data/rack_store.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';

/// Encapsulates rack-related mutations for a layout (assign/delete/split).
class LayoutActions {
  LayoutActions({required this.store});

  final RacksStore store;

  Future<void> assignRack({
    required String layoutId,
    required String objectId,
    required RackMeta meta,
  }) => store.upsert(layoutId: layoutId, objectId: objectId, meta: meta);

  Future<void> deleteRack({
    required String layoutId,
    required String objectId,
  }) => store.delete(layoutId: layoutId, objectId: objectId);

  Future<void> splitRack({
    required String layoutId,
    required String objectId,
    required double splitLocalX,
    bool cloneRackMeta = true,
  }) => store.splitEmptyRackByLocalXInLayoutArray(
        layoutId: layoutId,
        objectId: objectId,
        splitLocalX: splitLocalX,
        cloneRackMeta: cloneRackMeta,
      );
}

/// Provides LayoutActions with an authenticated RacksStore.
final layoutActionsProvider =
    Provider.family<LayoutActions?, String>((ref, layoutId) {
  final authController = ref.read(authControllerProvider);
  final firestore = ref.read(firebaseFirestoreProvider);
  final user = authController.auth.currentUser;
  if (user == null) return null;
  final store = RacksStore(firestore, currentUserId: user.uid);
  return LayoutActions(store: store);
});
