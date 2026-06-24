import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:slam_test/src/core/auth/auth_controller.dart';
import 'package:slam_test/src/core/logging/app_logger.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/room_scanner.dart';

/// Core Firebase services
final firebaseFirestoreProvider = Provider<FirebaseFirestore>((ref) {
  return FirebaseFirestore.instance;
});

final firebaseAuthProvider = Provider<FirebaseAuth>((ref) {
  return FirebaseAuth.instance;
});

final firebaseStorageProvider = Provider<FirebaseStorage>((ref) {
  return FirebaseStorage.instance;
});

/// Simple logger to keep logging consistent and testable.
final appLoggerProvider = Provider<AppLogger>((_) => const AppLogger());

/// Auth controller (email/pass + anonymous).
final authControllerProvider = Provider<AuthController>((ref) {
  final auth = ref.watch(firebaseAuthProvider);
  final logger = ref.watch(appLoggerProvider);
  return AuthController(auth: auth, logger: logger);
});

/// Current auth state.
final authStateChangesProvider = StreamProvider<User?>(
  (ref) => ref.watch(firebaseAuthProvider).authStateChanges(),
);

/// Current user id (null until auth completes).
final currentUserIdProvider = Provider<String?>((ref) {
  final user = ref.watch(authStateChangesProvider).maybeWhen(
        data: (u) => u,
        orElse: () => null,
      );
  return user?.uid;
});

/// ParcelShopManager with injected dependencies.
final parcelShopManagerProvider = Provider<ParcelShopManager>((ref) {
  final firestore = ref.watch(firebaseFirestoreProvider);
  final storage = ref.watch(firebaseStorageProvider);
  final logger = ref.watch(appLoggerProvider);
  final userId = ref.watch(currentUserIdProvider);

  return ParcelShopManager(
    firestore: firestore,
    storage: storage,
    logger: logger,
    userId: userId,
    allowDevFallbackUser: false,
  );
});
