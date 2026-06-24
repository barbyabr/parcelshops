import 'dart:async';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:flutter_hooks/flutter_hooks.dart';
import 'package:flutter/services.dart';
import 'package:hooks_riverpod/hooks_riverpod.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:slam_test/src/features/scan_parcels/presentation/screens/rack_view_screen.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/room_shell_models.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/providers/layout_viewer_providers.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/providers/layout_actions_provider.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/providers/layout_doc_provider.dart';
import 'package:slam_test/src/core/services/ar_service_provider.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/widgets/rack_detail_sheet.dart';

// widgets split out:
import 'package:slam_test/src/features/layout_viewer/presentation/widgets/object_details_bottom_sheet.dart';
import 'package:slam_test/src/features/layout_viewer/presentation/widgets/assign_rack_sheet.dart';

class LayoutViewerScreen extends HookConsumerWidget {
  final String layoutId;
  final String layoutName;

  const LayoutViewerScreen({
    super.key,
    required this.layoutId,
    required this.layoutName,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authController = ref.read(authControllerProvider);
    final manager = useMemoized(() => ref.read(parcelShopManagerProvider), [
      ref,
    ]);
    final nativeViewLoading = useState(true);
    final authFuture = useFuture(
      useMemoized(() => authController.ensureSignedIn(), [authController]),
    );
    final actions = ref.watch(layoutActionsProvider(layoutId));
    final selectedObject2D = useState<ScannedObject?>(null);
    final splitTargetId = useState<String?>(null);

    useEffect(() {
      final uid = authFuture.data?.uid;
      if (uid != null) {
        unawaited(manager.initialize(providedUserId: uid));
      }
      return null;
    }, [authFuture.data?.uid]);

    final authReady =
        authFuture.connectionState == ConnectionState.done &&
        authFuture.data != null;

    // objects stream (via provider)
    final AsyncValue<List<ScannedObject>> objectsSnap = ref.watch(
      layoutObjectsProvider(layoutId),
    );
    // shell (walls/floors)
    final AsyncValue<RoomShell> shellSnap = ref.watch(
      layoutShellProvider(layoutId),
    );
    // rack metas stream (via provider)
    final AsyncValue<Map<String, RackMeta>> rackMetasSnap = ref.watch(
      rackMetasProvider(layoutId)
          as ProviderListenable<AsyncValue<Map<String, RackMeta>>>,
    );

    // layout doc (for model url)
    final layoutDocAsync = ref.watch(layoutDocProvider(layoutId));

    final arService = ref.read(arServiceProvider);

    final List<ScannedObject> objects = objectsSnap.value ?? [];
    final Map<String, RackMeta> rackMetas =
        rackMetasSnap.value ?? const <String, RackMeta>{};
    final RoomShell shell = shellSnap.value ?? RoomShell.empty;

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

    Future<void> showNative2DFromUsdz(String? modelUrl) async {
      if (modelUrl == null || modelUrl.isEmpty) {
        showSnack('No 3D model URL available.');
        return;
      }
      const channel = MethodChannel('slam/roomplan/floorplan');
      try {
        await channel.invokeMethod(
          'presentFloorPlanFromUsdz',
          {'url': modelUrl},
        );
      } catch (_) {
        showSnack('Unable to open native 2D view.');
      }
    }

    Future<void> launch3DViewer(String? modelUrl) async {
      if (modelUrl == null || modelUrl.isEmpty) {
        showSnack('No 3D model URL available.');
        return;
      }
      final ok = await arService.loadUsdzFromUrl(modelUrl);
      if (!ok && context.mounted) {
        showSnack('Unable to open 3D view. Check the model URL.');
      }
    }

    Future<void> assignTo(ScannedObject obj) async {
      final initial = rackMetas[obj.id];
      final result = await showModalBottomSheet<RackMeta>(
        context: context,
        isScrollControlled: true,
        builder: (_) => AssignRackSheet(initial: initial),
      );
      if (result != null) {
        if (actions == null) {
          showSnack('Not ready to assign rack. Try again.');
          return;
        }
        await actions.assignRack(
          layoutId: layoutId,
          objectId: obj.id,
          meta: result,
        );
        if (context.mounted) {
          showSnack(
            'Saved ${result.rackId} (${result.shelves} shelves)',
            error: false,
          );
        }
      }
    }

    Future<void> deleteRack(ScannedObject obj) async {
      final has = rackMetas.containsKey(obj.id);
      if (!has) {
        showSnack('No rack assigned to delete.', error: true);
        return;
      }
      if (actions == null) {
        showSnack('Not ready to delete rack. Try again.');
        return;
      }
      await actions.deleteRack(layoutId: layoutId, objectId: obj.id);
      if (context.mounted) showSnack('Rack deleted', error: false);
    }

    Future<void> openRackViewScreen(ScannedObject obj) async {
      final meta = rackMetas[obj.id];
      await showModalBottomSheet<void>(
        context: context,
        isScrollControlled: true,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
        ),
        builder: (_) => RackDetailSheet(
          object: obj,
          meta: meta,
          layoutId: layoutId,
          parcelShopName: layoutName,
        ),
      );
    }

    if (!authReady) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: Text(layoutName),
        backgroundColor: const Color(0xFF0B2B50),
        foregroundColor: Colors.white,
        elevation: 0,
        actions: [
          IconButton(
            icon: const Icon(Icons.view_in_ar),
            tooltip: 'View in 3D / AR',
            onPressed: () {
              final doc = layoutDocAsync.value;
              final modelUrl = doc?.data()?['usdzModelUrl'] as String?;
              if (!layoutDocAsync.isLoading) {
                launch3DViewer(modelUrl);
              }
            },
          ),
        ],
      ),

      bottomSheet: selectedObject2D.value != null
          ? ObjectDetailsBottomSheet(
              object: selectedObject2D.value!,
              hasRack: rackMetas.containsKey(selectedObject2D.value!.id),
              onAssignIfMissing: () => assignTo(selectedObject2D.value!),
              onDeleteRack: () => deleteRack(selectedObject2D.value!),
              onOpenRackView: () => openRackViewScreen(selectedObject2D.value!),
              onSplitRequested: () {
                splitTargetId.value = selectedObject2D.value!.id;
                showSnack(
                  'Drag a split line inside the rack, then release.',
                  error: false,
                );
              },
              onClose: () => selectedObject2D.value = null,
            )
          : null,

      body: Builder(
        builder: (ctx) {
          if (objectsSnap.isLoading && objects.isEmpty) {
            return const Center(child: CircularProgressIndicator());
          }
          if (objectsSnap.hasError) {
            return Center(
              child: Text(
                'Error fetching layout objects: ${objectsSnap.error}',
                style: const TextStyle(color: Colors.white),
              ),
            );
          }
          if (objects.isEmpty) {
            return const Center(
              child: Text(
                'No objects found in this layout.',
                style: TextStyle(color: Colors.white),
              ),
            );
          }

          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFD166),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.layers_outlined,
                        color: Color(0xFF0B2B50),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${objects.length} objects • ${rackMetas.length} racks',
                              style: const TextStyle(
                                color: Color(0xFF0B2B50),
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                  child: Card(
                    color: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    elevation: 3,
                    child: Builder(
                      builder: (context) {
                        final modelUrl =
                            layoutDocAsync.value?.data()?['usdzModelUrl'] as String?;
                        if (layoutDocAsync.isLoading || modelUrl == null || modelUrl.isEmpty) {
                          return const Center(child: CircularProgressIndicator());
                        }
                        if (defaultTargetPlatform != TargetPlatform.iOS) {
                          return const Center(child: Text('Native 2D view is iOS only.'));
                        }
                        return Stack(
                          children: [
                            UiKitView(
                              viewType: 'slam/roomplan/floorplan_view',
                              layoutDirection: TextDirection.ltr,
                              creationParams: {'url': modelUrl},
                              creationParamsCodec: const StandardMessageCodec(),
                              onPlatformViewCreated: (id) {
                                final channel = MethodChannel(
                                  'slam/roomplan/floorplan_view_events_$id',
                                );
                                channel.setMethodCallHandler((call) async {
                                  if (call.method == 'onObjectTap') {
                                    final id = call.arguments['id'] as String?;
                                    final dimsArg = call.arguments['dimensions'] as Map?;
                                    final dims = Dimensions(
                                      length: (dimsArg?['length'] as num?)?.toDouble() ?? 0,
                                      width: (dimsArg?['width'] as num?)?.toDouble() ?? 0,
                                      height: (dimsArg?['height'] as num?)?.toDouble() ?? 0,
                                    );
                                    if (id != null) {
                                      final tapped = objects.firstWhere(
                                        (o) => o.id == id,
                                        orElse: () => ScannedObject(
                                          id: id,
                                          type: '',
                                          dimensions: dims,
                                          transformMatrix: List.filled(16, 0),
                                        ),
                                      );
                                      selectedObject2D.value = tapped;
                                    }
                                  }
                                  if (call.method == 'onError') {
                                    final msg = call.arguments['message'] as String? ?? 'Native 2D failed.';
                                    showSnack(msg);
                                  }
                                });
                                nativeViewLoading.value = false;
                              },
                            ),
                            if (nativeViewLoading.value)
                              const Positioned.fill(
                                child: ColoredBox(
                                  color: Colors.white70,
                                  child: Center(
                                    child: CircularProgressIndicator(),
                                  ),
                                ),
                              ),
                          ],
                        );
                      },
                    ),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  static double _yawFromMatrix(List<double> m) => math.atan2(m[8], m[0]);
}
