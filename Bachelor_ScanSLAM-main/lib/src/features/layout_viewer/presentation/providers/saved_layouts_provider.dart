import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:slam_test/src/core/providers/firebase_providers.dart';

/// Loads the list of saved layouts (public read) while ensuring the caller is
/// signed in so the manager has a UID for uploads/other writes.
final savedLayoutsProvider = FutureProvider.family<Map<String, String>, int>((
  ref,
  refreshKey,
) async {
  final authController = ref.read(authControllerProvider);
  final manager = ref.read(parcelShopManagerProvider);
  final user = await authController.ensureSignedIn();
  await manager.initialize(providedUserId: user.uid);
  return manager.getAllLayouts();
});

/// Stream of liked layout IDs for the current user.
final likedLayoutsProvider = StreamProvider<List<String>>((ref) async* {
  final authController = ref.read(authControllerProvider);
  final firestore = ref.read(firebaseFirestoreProvider);
  final user = await authController.ensureSignedIn();
  yield* firestore
      .collection('users')
      .doc(user.uid)
      .collection('likedLayouts')
      .snapshots()
      .map((snap) => snap.docs.map((d) => d.id).toList());
});
