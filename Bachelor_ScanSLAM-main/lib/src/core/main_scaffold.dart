import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';

import 'package:slam_test/src/features/layout_viewer/presentation/providers/saved_layouts_provider.dart';

class MainScaffold extends ConsumerWidget {
  const MainScaffold({super.key, required this.navigationShell});

  // The navigation shell is provided by go_router and contains the content for the selected tab.
  final StatefulNavigationShell navigationShell;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final likedAsync = ref.watch(likedLayoutsProvider);
    final bottomPadding = MediaQuery.of(context).padding.bottom;
    final barHeight = kBottomNavigationBarHeight + bottomPadding + 12;

    void openFirstLiked() {
      final likedIds = likedAsync.asData?.value;
      if (likedIds == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Loading liked layouts...')),
        );
        return;
      }
      if (likedIds.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('You have no liked layouts yet.')),
        );
        return;
      }

      final layoutId = likedIds.first;
      // Switch to the layouts branch and open the liked layout.
      navigationShell.goBranch(0, initialLocation: false);
      context.goNamed(
        'layoutViewer',
        pathParameters: {'layoutId': layoutId},
        queryParameters: {'name': 'Liked layout'},
      );
    }

    return Scaffold(
      // The body is the actual page content for the current tab.
      body: navigationShell,
      bottomNavigationBar: ColoredBox(
        color: const Color(0xFF0B2B50),
        child: SafeArea(
          top: false,
          child: SizedBox(
            height: barHeight,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                BottomNavigationBar(
                  backgroundColor: Colors.transparent,
                  elevation: 0,
                  selectedItemColor: const Color(0xFFFFD166),
                  unselectedItemColor: Colors.white70,
                  // The currentIndex is managed by the navigationShell.
                  currentIndex: navigationShell.currentIndex,
                  items: const [
                    BottomNavigationBarItem(
                      icon: Icon(Icons.list_alt),
                      label: 'Layouts',
                    ),
                    BottomNavigationBarItem(
                      icon: Icon(Icons.camera_alt_outlined),
                      label: 'Scan',
                    ),
                    // Add more items here for other tabs like 'Profile'
                  ],
                  // This function is called when a tab is tapped.
                  onTap: (index) {
                    navigationShell.goBranch(
                      index,
                      initialLocation: index == navigationShell.currentIndex,
                    );
                  },
                ),
                Positioned(
                  top: -12,
                  child: GestureDetector(
                    onTap: openFirstLiked,
                    child: Container(
                      width: 64,
                      height: 64,
                      decoration: const BoxDecoration(
                        shape: BoxShape.circle,
                        color: Color(0xFF0B7DF2),
                      ),
                      child: const Icon(
                        Icons.bookmark_rounded,
                        color: Colors.white,
                        size: 30,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
