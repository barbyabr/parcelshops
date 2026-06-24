import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/layout_viewer/data/rack_store.dart';
import 'package:slam_test/src/features/layout_viewer/domain/layout_repository.dart';

class LayoutRepositoryImpl implements LayoutRepository {
  final RacksStore store;
  LayoutRepositoryImpl(this.store);

  @override
  Future<void> upsert({
    required String layoutId,
    required String objectId,
    required RackMeta meta,
  }) => store.upsert(layoutId: layoutId, objectId: objectId, meta: meta);

  @override
  Future<void> delete({required String layoutId, required String objectId}) =>
      store.delete(layoutId: layoutId, objectId: objectId);

  @override
  Stream<Map<String, RackMeta>> watch(String layoutId) => store.watch(layoutId);

  @override
  Future<void> splitRackVerticallyInLayoutArray({
    required String layoutId,
    required String objectId,
    required double splitLocalX,
    bool cloneRackMeta = true,
  }) => store.splitEmptyRackByLocalXInLayoutArray(
    layoutId: layoutId,
    objectId: objectId,
    splitLocalX: splitLocalX,
    cloneRackMeta: cloneRackMeta,
  );
}
