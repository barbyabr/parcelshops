import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:slam_test/src/features/scan_parcels/presentation/screens/rack_scan_screen.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';
import 'package:slam_test/src/features/scan_parcels/presentation/screens/rack_view_screen.dart';

/// Compact rack detail sheet (read-only info + parcels).
class RackDetailSheet extends StatelessWidget {
  final ScannedObject object;
  final RackMeta? meta;
  final String layoutId;
  final String parcelShopName;

  const RackDetailSheet({
    super.key,
    required this.object,
    required this.layoutId,
    required this.parcelShopName,
    this.meta,
  });

  @override
  Widget build(BuildContext context) {
    final dims = object.dimensions;
    final shelves = meta?.shelves ?? 0;
    final rackId = meta?.rackId.isNotEmpty == true ? meta!.rackId : 'Rack';
    final parcels = object.parcelIds;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        rackId,
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0B2B50),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${dims.length.toStringAsFixed(2)}m × ${dims.width.toStringAsFixed(2)}m × ${dims.height.toStringAsFixed(2)}m',
                        style: const TextStyle(
                          fontSize: 14,
                          color: Color(0xFF455A64),
                        ),
                      ),
                    ],
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              _InfoRow(label: 'Shelves', value: shelves > 0 ? '$shelves' : '—'),
              _InfoRow(
                label: 'Order',
                value: meta == null
                    ? '—'
                    : (meta!.topToBottom ? 'Top → Bottom' : 'Bottom → Top'),
              ),
              const SizedBox(height: 12),
              if (shelves > 0) _ShelfList(shelves: shelves, meta: meta),
              if (parcels.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(
                  'Parcels (${parcels.length})',
                  style: const TextStyle(
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
                    color: Color(0xFF0B2B50),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: parcels
                      .take(50)
                      .map(
                        (p) => GestureDetector(
                          onLongPress: () async {
                            await Clipboard.setData(ClipboardData(text: p));
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Parcel ID copied'),
                                  duration: Duration(seconds: 1),
                                ),
                              );
                            }
                          },
                          child: Chip(
                            label: Text(p, overflow: TextOverflow.ellipsis),
                            backgroundColor: const Color(0xFFE3F2FD),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: const BorderSide(color: Color(0xFF90CAF9)),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                if (parcels.length > 50)
                  Padding(
                    padding: const EdgeInsets.only(top: 6),
                    child: Text(
                      '+${parcels.length - 50} more',
                      style: const TextStyle(color: Color(0xFF607D8B)),
                    ),
                  ),
              ] else ...[
                const SizedBox(height: 12),
                const Text(
                  'No parcels assigned yet.',
                  style: TextStyle(color: Color(0xFF607D8B)),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: meta == null
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => LiveRackScanScreen(
                                parcelShopName: parcelShopName,
                                layoutId: layoutId,
                                rackObjectId: object.id,
                                rackMeta: meta!,
                              ),
                            ),
                          );
                        },
                  icon: const Icon(Icons.qr_code_scanner),
                  label: const Text('Scan & auto-assign parcels'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final String label;
  final String value;
  const _InfoRow({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Expanded(
            child: Text(
              label,
              style: const TextStyle(color: Color(0xFF607D8B)),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              color: Color(0xFF0B2B50),
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _ShelfList extends StatelessWidget {
  final int shelves;
  final RackMeta? meta;
  const _ShelfList({required this.shelves, required this.meta});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F7FA),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Shelves',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: Color(0xFF263238),
            ),
          ),
          const SizedBox(height: 8),
          Column(
            children: List.generate(shelves, (i) {
              final label = meta?.shelfLabel(i) ?? 'S${i + 1}';
              return Padding(
                padding: const EdgeInsets.symmetric(vertical: 4),
                child: Row(
                  children: [
                    Container(
                      width: 8,
                      height: 32,
                      decoration: BoxDecoration(
                        color: const Color(0xFF90CAF9),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 32,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: const Color(0xFFCFD8DC)),
                        ),
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              label,
                              style: const TextStyle(
                                fontWeight: FontWeight.w600,
                                color: Color(0xFF0B2B50),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFE1F5FE),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: const Text(
                                'parcels: —',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF0277BD),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              );
            }),
          ),
        ],
      ),
    );
  }
}
