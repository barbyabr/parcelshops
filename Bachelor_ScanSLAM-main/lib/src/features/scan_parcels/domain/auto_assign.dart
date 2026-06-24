// lib/src/features/shelf_assign/domain/auto_assign.dart
import 'dart:math' as math;
import 'dart:ui';

import 'entities.dart';

String? chooseRackPrefix({
  required String? rackMetaId,
  required List<ShelfMarker> markers,
}) {
  final fromMeta = (rackMetaId != null && rackMetaId.isNotEmpty)
      ? rackMetaId[0].toUpperCase()
      : null;

  if (fromMeta != null && markers.any((m) => m.prefix == fromMeta)) {
    return fromMeta;
  }
  if (markers.isEmpty) return fromMeta;

  final counts = <String, int>{};
  for (final m in markers) {
    counts[m.prefix] = (counts[m.prefix] ?? 0) + 1;
  }
  final sorted = counts.entries.toList()
    ..sort((a, b) => b.value.compareTo(a.value));
  return sorted.first.key;
}

/// Project a point onto the vertical center axis of the rack (topMid->botMid)
/// returns t in [0..1], 0 = top, 1 = bottom
double rackV01FromPx({
  required Offset p,
  required Offset tl,
  required Offset tr,
  required Offset br,
  required Offset bl,
}) {
  final topMid = Offset((tl.dx + tr.dx) / 2, (tl.dy + tr.dy) / 2);
  final botMid = Offset((bl.dx + br.dx) / 2, (bl.dy + br.dy) / 2);
  final axis = botMid - topMid;
  final numer = ((p.dx - topMid.dx) * axis.dx) + ((p.dy - topMid.dy) * axis.dy);
  final denom = (axis.dx * axis.dx + axis.dy * axis.dy);
  final t = denom == 0 ? 0.0 : (numer / denom);
  return t.clamp(0.0, 1.0);
}

List<ShelfBand> computeShelfBands({
  required List<ShelfMarker> markersForPrefix,
  required Offset tl,
  required Offset tr,
  required Offset br,
  required Offset bl,
}) {
  if (markersForPrefix.isEmpty) return const [];

  final byShelf = <int, List<double>>{};
  for (final m in markersForPrefix) {
    final v = rackV01FromPx(p: m.px, tl: tl, tr: tr, br: br, bl: bl);
    (byShelf[m.shelf] ??= []).add(v);
  }

  final centers =
      byShelf.entries
          .map(
            (e) => MapEntry(
              e.key,
              e.value.reduce((a, b) => a + b) / e.value.length,
            ),
          )
          .toList()
        ..sort((a, b) => a.key.compareTo(b.key));

  if (centers.isEmpty) return const [];

  final bands = <ShelfBand>[];
  for (int i = 0; i < centers.length; i++) {
    final shelf = centers[i].key;
    final vC = centers[i].value;
    final vTop = i == 0
        ? math.max(0.0, vC - (centers[i + 1].value - vC) / 2)
        : (centers[i - 1].value + vC) / 2;
    final vBot = i == centers.length - 1
        ? math.min(1.0, vC + (vC - centers[i - 1].value) / 2)
        : (vC + centers[i + 1].value) / 2;

    bands.add(ShelfBand(shelf: shelf, vCenter: vC, vTop: vTop, vBottom: vBot));
  }
  return bands;
}

int? shelfForV(double v, List<ShelfBand> bands) {
  for (final b in bands) {
    if (v >= b.vTop && v < b.vBottom) return b.shelf;
  }
  return null;
}

({List<ShelfBand> bands, String prefix, List<Assignment> assigns})
autoAssignParcels(DetectionInput di) {
  // 1) extract shelf markers from barcodes
  final markers = <ShelfMarker>[];
  for (final b in di.barcodes) {
    final m = tryParseShelfMarker(b.raw, b.box);
    if (m != null) markers.add(m);
  }

  // 2) decide prefix (A/B/…)
  final prefix = chooseRackPrefix(rackMetaId: di.rackMetaId, markers: markers);
  if (prefix == null) return (bands: const [], prefix: '', assigns: const []);

  final picked = markers.where((m) => m.prefix == prefix).toList();
  if (picked.isEmpty) {
    return (bands: const [], prefix: prefix, assigns: const []);
  }

  // 3) build shelf bands
  final bands = computeShelfBands(
    markersForPrefix: picked,
    tl: di.tl,
    tr: di.tr,
    br: di.br,
    bl: di.bl,
  );
  if (bands.isEmpty) {
    return (bands: const [], prefix: prefix, assigns: const []);
  }

  // 4) classify parcels
  final assigns = <Assignment>[];
  final parcels = <DetectionBox>[
    ...di.qrs,
    ...di.barcodes.where((b) => !isShelfCode(b.raw)),
  ];
  for (final p in parcels) {
    final v = rackV01FromPx(
      p: p.box.center,
      tl: di.tl,
      tr: di.tr,
      br: di.br,
      bl: di.bl,
    );
    final shelf = shelfForV(v, bands);
    if (shelf != null) assigns.add(Assignment(code: p.raw, shelf: shelf));
  }

  return (bands: bands, prefix: prefix, assigns: assigns);
}
