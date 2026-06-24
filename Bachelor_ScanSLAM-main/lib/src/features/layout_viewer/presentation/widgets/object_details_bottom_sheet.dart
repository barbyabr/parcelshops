import 'package:flutter/material.dart';
import 'package:slam_test/src/features/scan_parcelshop/data/scanned_object_model.dart';

class ObjectDetailsBottomSheet extends StatelessWidget {
  final ScannedObject object;
  final bool hasRack;
  final VoidCallback onAssignIfMissing;
  final VoidCallback onDeleteRack;
  final VoidCallback onOpenRackView;
  final VoidCallback onClose;
  final VoidCallback? onSplitRequested;

  const ObjectDetailsBottomSheet({
    super.key,
    required this.object,
    required this.hasRack,
    required this.onAssignIfMissing,
    required this.onDeleteRack,
    required this.onOpenRackView,
    required this.onClose,
    this.onSplitRequested,
  });

  @override
  Widget build(BuildContext context) {
    final dims = object.dimensions;
    return Material(
      elevation: 12,
      color: Colors.white,
      borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.inventory_2_outlined,
                      color: Color(0xFF0B2B50)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      object.manualId.isNotEmpty ? object.manualId : object.id,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B2B50),
                          ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  IconButton(onPressed: onClose, icon: const Icon(Icons.close)),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Type: ${object.type}',
                style: const TextStyle(color: Colors.black87),
              ),
              const SizedBox(height: 4),
              Text(
                'Size (m): W ${dims.width.toStringAsFixed(3)} × '
                'L ${dims.length.toStringAsFixed(3)} × '
                'H ${dims.height.toStringAsFixed(3)}',
                style: const TextStyle(color: Colors.black87),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 8,
                children: [
                  if (hasRack)
                    ElevatedButton.icon(
                      onPressed: onDeleteRack,
                      icon: const Icon(Icons.delete_outline),
                      label: const Text('Delete rack'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: Colors.redAccent,
                        foregroundColor: Colors.white,
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    )
                  else
                    ElevatedButton.icon(
                      onPressed: onAssignIfMissing,
                      icon: const Icon(Icons.badge_outlined),
                      label: const Text('Assign rack'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFFFFD166),
                        foregroundColor: const Color(0xFF0B2B50),
                        minimumSize: const Size(0, 44),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  OutlinedButton.icon(
                    onPressed: onOpenRackView,
                    icon: const Icon(Icons.open_in_new),
                    label: const Text('Open rack view'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF0B2B50),
                      side: const BorderSide(color: Color(0xFF0B2B50)),
                      minimumSize: const Size(0, 44),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
