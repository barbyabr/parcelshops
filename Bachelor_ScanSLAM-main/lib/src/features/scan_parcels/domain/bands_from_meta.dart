import 'shelf_types.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';

/// Build uniformly spaced shelf bands + IDs based on RackMeta:
/// - meta.rackId is the letter ("A") — change to meta.prefix if you prefer.
/// - Bands are labeled A1..A{N}, honoring topToBottom ordering.
/// - Fractions go 0.0 (top) → 1.0 (bottom).
List<ShelfBand> bandsFromMeta(RackMeta meta) {
  final shelves = meta.shelves.clamp(1, 50);
  final letter = (meta.rackId.isNotEmpty ? meta.rackId : (meta.prefix ?? ''))
      .trim();

  final List<ShelfBand> out = [];
  for (int i = 0; i < shelves; i++) {
    // display numbering (A1 at top if topToBottom==true)
    final displayIdx = meta.topToBottom ? i : (shelves - 1 - i);
    final shelfId = '$letter${displayIdx + 1}';

    out.add(
      ShelfBand(
        index: i,
        shelfId: shelfId,
        topFrac: i / shelves,
        bottomFrac: (i + 1) / shelves,
      ),
    );
  }
  return out;
}
