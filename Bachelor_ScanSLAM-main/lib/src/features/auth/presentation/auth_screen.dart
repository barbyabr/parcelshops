import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:firebase_auth/firebase_auth.dart';

import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/core/routing/navigation_provider.dart';

class AuthScreen extends HookConsumerWidget {
  const AuthScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authController = ref.read(authControllerProvider);
    final emailController = useTextEditingController();
    final passwordController = useTextEditingController();
    final loading = useState(false);
    final errorText = useState<String?>(null);
    const minPasswordLength = 6;

    String mapAuthError(FirebaseAuthException e) {
      switch (e.code) {
        case 'invalid-email':
          return 'Please enter a valid email address.';
        case 'user-not-found':
        case 'wrong-password':
          return 'Invalid email or password.';
        case 'weak-password':
          return 'Password is too weak (min $minPasswordLength chars).';
        case 'email-already-in-use':
          return 'An account already exists for this email.';
        default:
          return 'Sign-in failed. Please try again.';
      }
    }

    bool validateFields() {
      final email = emailController.text.trim();
      final pass = passwordController.text;
      if (email.isEmpty || !email.contains('@')) {
        errorText.value = 'Enter a valid email.';
        return false;
      }
      if (pass.length < minPasswordLength) {
        errorText.value =
            'Password must be at least $minPasswordLength characters.';
        return false;
      }
      return true;
    }

    Future<void> handle(Future<void> Function() action) async {
      loading.value = true;
      errorText.value = null;
      try {
        await action();
        if (context.mounted) {
          ScaffoldMessenger.of(
            context,
          ).showSnackBar(const SnackBar(content: Text('Signed in')));
          context.goNamed(AppRoute.savedLayouts.name);
        }
      } on FirebaseAuthException catch (e) {
        errorText.value = mapAuthError(e);
      } catch (_) {
        errorText.value = 'Something went wrong. Please try again.';
      } finally {
        loading.value = false;
      }
    }

    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle.light.copyWith(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: Brightness.light,
        statusBarBrightness: Brightness.dark,
      ),
      child: Scaffold(
        backgroundColor: const Color(0xFF0B2B50),
        body: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      vertical: 18,
                      horizontal: 16,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      children: [
                        const Icon(
                          Icons.inventory_2_outlined,
                          size: 48,
                          color: Color(0xFFFFD166),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'SlamScan',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(
                                color: const Color(0xFF0B2B50),
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Sign in to manage parcel layouts',
                          style: TextStyle(color: Colors.black87),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.grey.shade100,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: Colors.grey.shade200),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: emailController,
                          keyboardType: TextInputType.emailAddress,
                          style: const TextStyle(color: Colors.black87),
                          decoration: InputDecoration(
                            labelText: 'Email',
                            labelStyle: const TextStyle(color: Colors.black54),
                            filled: true,
                            fillColor: Colors.white,
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: Colors.grey.shade300,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: const BorderSide(
                                color: Color(0xFFFFD166),
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        TextField(
                          controller: passwordController,
                          obscureText: true,
                          style: const TextStyle(color: Colors.black87),
                          decoration: InputDecoration(
                            labelText: 'Password',
                            labelStyle: const TextStyle(color: Colors.black54),
                            filled: true,
                            fillColor: Colors.white,
                            enabledBorder: OutlineInputBorder(
                              borderSide: BorderSide(
                                color: Colors.grey.shade300,
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            focusedBorder: OutlineInputBorder(
                              borderSide: const BorderSide(
                                color: Color(0xFFFFD166),
                              ),
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),
                        if (errorText.value != null)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 8),
                            child: Text(
                              errorText.value!,
                              style: const TextStyle(color: Colors.redAccent),
                            ),
                          ),
                        ElevatedButton(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFFFFD166),
                            foregroundColor: const Color(0xFF0B2B50),
                            minimumSize: const Size.fromHeight(48),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: loading.value
                              ? null
                              : () {
                                  if (!validateFields()) return;
                                  handle(
                                    () =>
                                        authController.signInWithEmailPassword(
                                          email: emailController.text.trim(),
                                          password: passwordController.text,
                                        ),
                                  );
                                },
                          child: const Text('Sign in'),
                        ),
                        const SizedBox(height: 10),
                        OutlinedButton(
                          style: OutlinedButton.styleFrom(
                            minimumSize: const Size.fromHeight(48),
                            side: const BorderSide(
                              color: Color(0xFFFFD166),
                              width: 2,
                            ),
                            foregroundColor: Colors.grey.shade700,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          onPressed: loading.value
                              ? null
                              : () {
                                  if (!validateFields()) return;
                                  handle(
                                    () => authController
                                        .registerWithEmailPassword(
                                          email: emailController.text.trim(),
                                          password: passwordController.text,
                                        ),
                                  );
                                },
                          child: const Text(
                            'Create account',
                            style: TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextButton(
                          onPressed: loading.value
                              ? null
                              : () => handle(
                                  () => authController.ensureSignedIn(),
                                ),
                          style: TextButton.styleFrom(
                            foregroundColor: Colors.black54,
                          ),
                          child: const Text('Continue as guest'),
                        ),
                        if (loading.value) ...[
                          const SizedBox(height: 16),
                          const Center(child: CircularProgressIndicator()),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
