import 'package:flutter/material.dart';
import 'package:slam_test/src/features/scan_parcels/data/rack_model.dart';

class AssignRackSheet extends StatefulWidget {
  final RackMeta? initial;
  const AssignRackSheet({super.key, this.initial});

  @override
  State<AssignRackSheet> createState() => _AssignRackSheetState();
}

class _AssignRackSheetState extends State<AssignRackSheet> {
  final _form = GlobalKey<FormState>();
  late final TextEditingController _rackId = TextEditingController(
    text: widget.initial?.rackId ?? '',
  );
  late final TextEditingController _shelves = TextEditingController(
    text: (widget.initial?.shelves ?? 4).toString(),
  );
  late bool _topToBottom = widget.initial?.topToBottom ?? true;

  @override
  void dispose() {
    _rackId.dispose();
    _shelves.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_form.currentState!.validate()) return;
    final meta = RackMeta(
      rackId: _rackId.text.trim(),
      shelves: int.parse(_shelves.text.trim()),
      topToBottom: _topToBottom,
      prefix: null,
    );
    Navigator.pop(context, meta);
  }

  @override
  Widget build(BuildContext context) {
    final viewInsets = MediaQuery.of(context).viewInsets.bottom;
    return SafeArea(
      top: false,
      child: Material(
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
        child: Padding(
          padding: EdgeInsets.fromLTRB(16, 12, 16, 12 + viewInsets),
          child: Form(
            key: _form,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 12),
                  decoration: BoxDecoration(
                    color: Colors.grey.shade400,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Row(
                  children: const [
                    Text(
                      'Assign Rack',
                      style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    Spacer(),
                  ],
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _rackId,
                  decoration: const InputDecoration(
                    labelText: 'Rack ID',
                    hintText: 'e.g. R12',
                  ),
                  validator: (v) =>
                      (v == null || v.trim().isEmpty) ? 'Required' : null,
                ),
                const SizedBox(height: 8),
                TextFormField(
                  controller: _shelves,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Number of shelves',
                    hintText: 'e.g. 5',
                  ),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 1 || n > 50) return 'Enter 1..50';
                    return null;
                  },
                ),
                const SizedBox(height: 8),
                SwitchListTile(
                  value: _topToBottom,
                  onChanged: (v) => setState(() => _topToBottom = v),
                  title: const Text('Number top → bottom'),
                  subtitle: const Text('Off = bottom → top'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                ),
                const SizedBox(height: 12),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: _submit,
                    icon: const Icon(Icons.save),
                    label: const Text('Save'),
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
