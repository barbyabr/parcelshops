import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:slam_test/src/core/providers/firebase_providers.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/scan_parcels/data/shelf_scan_store.dart';
import 'package:slam_test/src/features/scan_parcels/domain/bands_from_meta.dart';
import 'package:slam_test/src/features/scan_parcels/domain/shelf_types.dart';
import 'package:slam_test/src/features/scan_parcels/presentation/providers/rack_scan_error_mapper.dart';
import 'package:slam_test/src/core/auth/auth_controller.dart';

part 'rack_scan_provider.g.dart';

class RackScanState {
  const RackScanState({
    this.isSaving = false,
    this.error,
    this.savedScanId,
    this.shelvesDetected = 0,
    this.parcelsDetected = 0,
  });

  final bool isSaving;
  final String? error;
  final String? savedScanId;
  final int shelvesDetected;
  final int parcelsDetected;

  RackScanState copyWith({
    bool? isSaving,
    String? error,
    String? savedScanId,
    int? shelvesDetected,
    int? parcelsDetected,
  }) {
    return RackScanState(
      isSaving: isSaving ?? this.isSaving,
      error: error,
      savedScanId: savedScanId ?? this.savedScanId,
      shelvesDetected: shelvesDetected ?? this.shelvesDetected,
      parcelsDetected: parcelsDetected ?? this.parcelsDetected,
    );
  }
}

@riverpod
class RackScan extends _$RackScan {
  @override
  RackScanState build() => const RackScanState();

  Future<void> saveScan({
    required String layoutId,
    required String rackObjectId,
    required RackMeta rackMeta,
    required List<String> shelfCodes,
    required List<String> parcelCodes,
    required List<DetectionBox> shelfDetections,
    required List<DetectionBox> qrDetections,
    required List<Assignment> assigns,
    String? rackLetterBias,
  }) async {
    state = state.copyWith(isSaving: true, error: null);
    try {
      // Ensure auth for Firestore rules.
      await ref.read(authControllerProvider).ensureSignedIn();

      final firestore = ref.read(firebaseFirestoreProvider);
      final store = ShelfScanStore(firestore);
      final bands = bandsFromMeta(rackMeta);

      final scanId = await store.saveScanResult(
        layoutId: layoutId,
        rackObjectId: rackObjectId,
        rackLetter: rackMeta.prefix ?? rackMeta.rackId,
        bands: bands,
        barcodes: shelfDetections,
        qrs: qrDetections,
        assignments: assigns,
        updateCurrentState: true,
        extraContext: {
          if (rackLetterBias != null) 'bias': rackLetterBias,
          'assignedBy': 'image_y_banding',
        },
      );
      state = state.copyWith(
        isSaving: false,
        savedScanId: scanId,
        shelvesDetected: shelfCodes.length,
        parcelsDetected: parcelCodes.length,
      );
    } on Exception catch (e) {
      state = state.copyWith(
        isSaving: false,
        error: mapRackScanError(e),
      );
    }
  }
}
