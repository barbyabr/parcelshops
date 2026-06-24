import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:go_router/go_router.dart';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:slam_test/src/core/routing/navigation_provider.dart';
import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/providers/saved_layouts_provider.dart'
    as layoutProviders;

// --- End Fake Layout Data ---

class SavedLayoutsScreen extends HookConsumerWidget {
  const SavedLayoutsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authController = ref.read(authControllerProvider);
    final refreshCounter = useState(0); // For pull-to-refresh
    final searchController = useTextEditingController();
    final searchText = useState('');

    void showSnack(String msg, {bool error = true}) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            msg,
            style: TextStyle(
              color: error ? Colors.white : const Color(0xFF0B2B50),
              fontWeight: FontWeight.w600,
            ),
          ),
          backgroundColor: error ? Colors.redAccent : const Color(0xFFFFD166),
        ),
      );
    }

    final layoutsAsync = ref.watch(
      layoutProviders.savedLayoutsProvider(refreshCounter.value),
    );
    final likedAsync = ref.watch(layoutProviders.likedLayoutsProvider);

    Future<void> toggleLike(String layoutId, String layoutName) async {
      final user = await authController.ensureSignedIn();
      final firestore = ref.read(firebaseFirestoreProvider);
      final likedCollection = firestore
          .collection('users')
          .doc(user.uid)
          .collection('likedLayouts');
      final doc = likedCollection.doc(layoutId);
      final snap = await doc.get();

      if (snap.exists) {
        await doc.delete();
        return;
      }

      // Only allow a single liked layout: clear others, then set this one.
      final existing = await likedCollection.get();
      final batch = firestore.batch();
      for (final d in existing.docs) {
        batch.delete(d.reference);
      }
      batch.set(doc, {
        'layoutName': layoutName,
        'likedAt': FieldValue.serverTimestamp(),
      });
      await batch.commit();
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Saved Layouts'),
        backgroundColor: const Color(0xFF0B2B50),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.person),
            tooltip: 'Account',
            onPressed: () => context.pushNamed(AppRoute.employeeInfo.name),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          refreshCounter.value++;
        },
        child: Builder(
          builder: (context) {
            if (layoutsAsync.isLoading) {
              return const Center(child: CircularProgressIndicator());
            }
            if (layoutsAsync.hasError) {
              WidgetsBinding.instance.addPostFrameCallback((_) {
                if (context.mounted) {
                  showSnack('Error fetching layouts: ${layoutsAsync.error}');
                }
              });
            }

            final layouts = layoutsAsync.value ?? {};
            final filtered = layouts.entries.where((entry) {
              final q = searchText.value.trim().toLowerCase();
              if (q.isEmpty) return true;
              return entry.value.toLowerCase().contains(q) ||
                  entry.key.toLowerCase().contains(q);
            }).toList();

            final likedIds = likedAsync.asData?.value ?? const <String>[];
            final likedLayouts = filtered
                .where((e) => likedIds.contains(e.key))
                .toList();
            final otherLayouts = filtered
                .where((e) => !likedIds.contains(e.key))
                .toList();

            return ListView(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Your scans',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0B2B50),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFD166).withOpacity(0.25),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          '${filtered.length}',
                          style: const TextStyle(
                            color: Color(0xFF0B2B50),
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  child: TextField(
                    controller: searchController,
                    onChanged: (v) => searchText.value = v,
                    decoration: InputDecoration(
                      prefixIcon: const Icon(Icons.search),
                      hintText: 'Search scans by name or ID',
                      filled: true,
                      fillColor: Colors.grey.shade200,
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                        borderSide: BorderSide.none,
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        vertical: 0,
                        horizontal: 12,
                      ),
                    ),
                    style: const TextStyle(color: Colors.black87),
                    cursorColor: const Color(0xFFFFD166),
                  ),
                ),

                const Divider(),
                if (likedLayouts.isNotEmpty) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        Text(
                          'My layouts',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0B2B50),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    margin: const EdgeInsets.symmetric(horizontal: 12),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 4, vertical: 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFAF6EC),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(
                        color: const Color(0xFFFFD166).withOpacity(0.7),
                        width: 1,
                      ),
                    ),
                    child: Column(
                      children: likedLayouts.map((entry) {
                        final layoutId = entry.key;
                        final layoutName = entry.value;
                        final isLiked = likedIds.contains(layoutId);
                        return _LayoutTile(
                          layoutId: layoutId,
                          layoutName: layoutName,
                          isLiked: isLiked,
                          highlighted: true,
                          onToggleLike: () => toggleLike(layoutId, layoutName),
                          onTap: () {
                            context.goNamed(
                              AppRoute.layoutViewer.name,
                              pathParameters: {'layoutId': layoutId},
                              queryParameters: {'name': layoutName},
                            );
                          },
                        );
                      }).toList(),
                    ),
                  ),
                  const Divider(),
                ],
                if (filtered.isEmpty && !layoutsAsync.isLoading)
                  const Padding(
                    padding: EdgeInsets.symmetric(
                      vertical: 40.0,
                      horizontal: 24.0,
                    ),
                    child: Center(
                      child: Text(
                        'No saved layouts found.\nTap the + button below to scan your first room.',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 16, color: Colors.black54),
                      ),
                    ),
                  )
                else ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        Text(
                          'All layouts',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF0B2B50),
                          ),
                        ),
                      ],
                    ),
                  ),
                  ...otherLayouts.map((entry) {
                    final layoutId = entry.key;
                    final layoutName = entry.value;
                    final isLiked = likedIds.contains(layoutId);
                    return _LayoutTile(
                      layoutId: layoutId,
                      layoutName: layoutName,
                      isLiked: isLiked,
                      onToggleLike: () => toggleLike(layoutId, layoutName),
                      onTap: () {
                        context.goNamed(
                          AppRoute.layoutViewer.name,
                          pathParameters: {'layoutId': layoutId},
                          queryParameters: {'name': layoutName},
                        );
                      },
                    );
                  }),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _LayoutTile extends StatelessWidget {
  const _LayoutTile({
    required this.layoutId,
    required this.layoutName,
    required this.isLiked,
    this.highlighted = false,
    required this.onToggleLike,
    required this.onTap,
  });

  final String layoutId;
  final String layoutName;
  final bool isLiked;
  final bool highlighted;
  final VoidCallback onToggleLike;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final highlightColor = highlighted
        ? const Color(0xFFFFD166).withOpacity(0.3)
        : const Color(0xFFFFD166).withOpacity(0.18);

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      child: Card(
        color: Colors.white,
        elevation: highlighted ? 2.2 : 1.2,
        shadowColor:
            highlighted ? const Color(0xFFFFD166).withOpacity(0.25) : null,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: highlighted
              ? BorderSide(
                  color: const Color(0xFFFFD166).withOpacity(0.8),
                  width: 1.1,
                )
              : BorderSide.none,
        ),
        child: ListTile(
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
          leading: CircleAvatar(
            backgroundColor: highlightColor,
            child: Icon(
              highlighted
                  ? Icons.star_rate_rounded
                  : Icons.maps_home_work_outlined,
              color: highlighted ? const Color(0xFF0B2B50) : Colors.black87,
            ),
          ),
          title: Text(
            layoutName,
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
          subtitle: Text(
            'ID: $layoutId',
            style: const TextStyle(letterSpacing: 0.2),
          ),
          trailing: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                icon: Icon(
                  isLiked ? Icons.favorite : Icons.favorite_border,
                  color: isLiked ? Colors.redAccent : Colors.black45,
                ),
                onPressed: onToggleLike,
                tooltip: isLiked ? 'Unlike' : 'Like',
              ),
              const Icon(Icons.chevron_right),
            ],
          ),
          onTap: onTap,
        ),
      ),
    );
  }
}
