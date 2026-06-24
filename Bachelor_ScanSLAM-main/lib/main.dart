import 'package:flutter/material.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart'; // 1. Import Riverpod
import 'package:slam_test/src/core/routing/navigation_provider.dart'; // 2. Import your router
import 'firebase_options.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  // 3. Wrap your app in a ProviderScope
  runApp(const ProviderScope(child: MyApp()));
}

// 4. Change MyApp to a ConsumerWidget to access providers
class MyApp extends ConsumerWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // 5. Watch the goRouter provider
    final router = ref.watch(goRouterProvider);

    // 6. Use MaterialApp.router
    return MaterialApp.router(
      title: 'SlamScan',
      theme: ThemeData(primarySwatch: Colors.indigo),
      routerConfig: router,
    );
  }
}
