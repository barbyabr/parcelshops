import 'package:flutter/material.dart' hide LayoutViewerScreen;
import 'package:go_router/go_router.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:slam_test/src/core/main_scaffold.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/screens/layout_viewer_screen.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/screens/saved_layouts_screen.dart';
import 'package:slam_test/src/features/scan_parcelshop/presentation/scanner_screen.dart';
import 'package:flutter/widgets.dart';
import 'package:slam_test/src/features/auth/presentation/auth_screen.dart';
import 'package:slam_test/src/features/auth/presentation/employee_info_screen.dart';

part 'navigation_provider.g.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>();
// Create separate navigator keys for each tab to preserve their state
final _shellNavigatorLayoutsKey = GlobalKey<NavigatorState>(
  debugLabel: 'ShellLayouts',
);
final _shellNavigatorScannerKey = GlobalKey<NavigatorState>(
  debugLabel: 'ShellScanner',
);

enum AppRoute {
  savedLayouts(name: 'savedLayouts', path: '/'),
  scanner(name: 'scanner', path: '/scanner'),
  layoutViewer(name: 'layoutViewer', path: '/layout/:layoutId'),
  auth(name: 'auth', path: '/auth'),
  employeeInfo(name: 'employeeInfo', path: '/account');

  const AppRoute({required this.name, required this.path});
  final String name;
  final String path;
}

@Riverpod(keepAlive: true)
GoRouter goRouter(Ref ref) {
  return GoRouter(
    navigatorKey: _rootNavigatorKey,
    initialLocation: AppRoute.auth.path,
    debugLogDiagnostics: false,
    routes: [
      GoRoute(
        path: AppRoute.auth.path,
        name: AppRoute.auth.name,
        builder: (context, state) => const AuthScreen(),
      ),
      GoRoute(
        path: AppRoute.employeeInfo.path,
        name: AppRoute.employeeInfo.name,
        builder: (context, state) => const EmployeeInfoScreen(),
        parentNavigatorKey: _rootNavigatorKey,
      ),
      // StatefulShellRoute is the main entry for your tabbed navigation
      StatefulShellRoute.indexedStack(
        builder: (context, state, navigationShell) {
          // The builder returns your main scaffold with the bottom nav bar
          return MainScaffold(navigationShell: navigationShell);
        },
        branches: [
          // The first branch, or tab
          StatefulShellBranch(
            navigatorKey: _shellNavigatorLayoutsKey,
            routes: [
              GoRoute(
                path: AppRoute.savedLayouts.path,
                name: AppRoute.savedLayouts.name,
                builder: (context, state) => const SavedLayoutsScreen(),
                routes: [
                  GoRoute(
                    path: AppRoute.layoutViewer.path,
                    name: AppRoute.layoutViewer.name,
                    builder: (context, state) {
                      final layoutId = state.pathParameters['layoutId']!;
                      final layoutName =
                          state.uri.queryParameters['name'] ?? 'Layout';
                      return LayoutViewerScreen(
                        layoutId: layoutId,
                        layoutName: layoutName,
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
          // The second branch, or tab
          StatefulShellBranch(
            navigatorKey: _shellNavigatorScannerKey,
            routes: [
              GoRoute(
                path: AppRoute.scanner.path,
                name: AppRoute.scanner.name,
                builder: (context, state) => const ParcelShopMapperScreen(),
              ),
            ],
          ),
        ],
      ),
    ],
  );
}
