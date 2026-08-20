import 'package:flutter/material.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';

String prettyEnum(Enum value) {
  final raw = value.name.replaceAllMapped(
    RegExp(r'([A-Z])'),
    (m) => ' ${m.group(1)}',
  );
  return raw.isEmpty ? raw : '${raw[0].toUpperCase()}${raw.substring(1)}';
}

Future<String?> askText(
  BuildContext context, {
  required String title,
  String label = 'Value',
  String initial = '',
  TextInputType? keyboardType,
}) async {
  final controller = TextEditingController(text: initial);
  final initialValue = initial.trim();
  return showDialog<String>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setDialogState) {
        final value = controller.text.trim();
        final canSave = value.isNotEmpty && value != initialValue;
        return AlertDialog(
          title: Text(title),
          content: TextField(
            controller: controller,
            keyboardType: keyboardType,
            autofocus: true,
            decoration: InputDecoration(labelText: label),
            onChanged: (_) => setDialogState(() {}),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: canSave
                  ? () => Navigator.pop(context, controller.text.trim())
                  : null,
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}

Future<void> showError(BuildContext context, Object error) async {
  if (!context.mounted) return;
  ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(error.toString())));
}

class OrderItemsView extends StatelessWidget {
  const OrderItemsView({super.key, required this.items, this.compact = false});
  final List<OrderItem> items;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const Text('No item lines found.');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final item in items)
          Padding(
            padding: EdgeInsets.symmetric(vertical: compact ? 2 : 5),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 38, child: Text('${item.quantity}×')),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      if (item.modifiers.isNotEmpty || item.options.isNotEmpty)
                        Text(
                          [
                            ...item.modifiers.map((m) => m.name),
                            ...item.options.map((o) => o.name),
                          ].join(', '),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      if (item.notes.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 6.0),
                          child: Text(
                            'Note: ${item.notes}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  fontStyle: FontStyle.italic,
                                  color: Theme.of(
                                    context,
                                  ).colorScheme.onSurface,
                                ),
                          ),
                        ),
                    ],
                  ),
                ),
                Text(formatMoney(item.lineTotalCents)),
                if (item.served)
                  const Padding(
                    padding: EdgeInsets.only(left: 8),
                    child: Icon(Icons.check, size: 18),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.icon});
  final String label;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Chip(
    avatar: icon == null ? null : Icon(icon, size: 16),
    label: Text(label),
    visualDensity: VisualDensity.compact,
  );
}
