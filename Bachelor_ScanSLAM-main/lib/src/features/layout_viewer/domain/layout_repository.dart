import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';

abstract class LayoutRepository {
  // racks meta
  Future<void> upsert({
    required String layoutId,
    required String objectId,
    required RackMeta meta,
  });
  Future<void> delete({required String layoutId, required String objectId});
  Stream<Map<String, RackMeta>> watch(String layoutId);

  // split
  Future<void> splitRackVerticallyInLayoutArray({
    required String layoutId,
    required String objectId,
    required double splitLocalX,
    bool cloneRackMeta = true,
  });
}
