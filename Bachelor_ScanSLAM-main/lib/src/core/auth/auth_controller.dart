import 'package:firebase_auth/firebase_auth.dart';

import 'package:slam_test/src/core/logging/app_logger.dart';

class AuthController {
  AuthController({required this.auth, required this.logger});

  final FirebaseAuth auth;
  final AppLogger logger;

  Future<User> ensureSignedIn({bool allowAnonymous = true}) async {
    final current = auth.currentUser;
    if (current != null) return current;
    if (!allowAnonymous) {
      throw StateError('User not authenticated and anonymous sign-in disabled.');
    }
    final cred = await auth.signInAnonymously();
    logger.info('Signed in anonymously', data: {'uid': cred.user?.uid});
    return cred.user!;
  }

  Future<UserCredential> signInWithEmailPassword({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await auth.signInWithEmailAndPassword(
        email: email,
        password: password,
      );
      logger.info('Signed in with email', data: {'uid': cred.user?.uid});
      return cred;
    } on FirebaseAuthException catch (e, st) {
      logger.error('Email sign-in failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<UserCredential> registerWithEmailPassword({
    required String email,
    required String password,
  }) async {
    try {
      final cred = await auth.createUserWithEmailAndPassword(
        email: email,
        password: password,
      );
      logger.info('Registered with email', data: {'uid': cred.user?.uid});
      return cred;
    } on FirebaseAuthException catch (e, st) {
      logger.error('Registration failed', error: e, stackTrace: st);
      rethrow;
    }
  }

  Future<void> signOut() async {
    await auth.signOut();
    logger.info('Signed out');
  }

  Future<void> deleteCurrentUser() async {
    final user = auth.currentUser;
    if (user == null) {
      throw StateError('No authenticated user to delete.');
    }
    try {
      await user.delete();
      logger.info('User deleted', data: {'uid': user.uid});
    } on FirebaseAuthException catch (e, st) {
      logger.error('User deletion failed', error: e, stackTrace: st);
      rethrow;
    }
  }
}
