import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/core/data/firestore_paths.dart';

/// Fetches the layout document once for AR model URL, etc.
final layoutDocProvider = FutureProvider.family<
    DocumentSnapshot<Map<String, dynamic>>, String>((ref, layoutId) async {
  final firestore = ref.read(firebaseFirestoreProvider);
  return firestore.collection(FirestoreCollections.layouts).doc(layoutId).get();
});
