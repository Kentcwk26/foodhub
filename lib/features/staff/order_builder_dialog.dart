import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/utils/money.dart';
import '../../domain/models/models.dart';

class StaffOrderDraft {
  const StaffOrderDraft({required this.lines, this.customerName = ''});
  final List<CartLine> lines;
  final String customerName;
}

Future<StaffOrderDraft?> showStaffOrderBuilder(
  BuildContext context, {
  required List<MenuItem> menu,
  bool askCustomerName = false,
  String title = 'Add Order',
}) {
  return showDialog<StaffOrderDraft>(
    context: context,
    builder: (_) => _OrderBuilderDialog(
      menu: menu,
      askCustomerName: askCustomerName,
      title: title,
    ),
  );
}

class _OrderBuilderDialog extends StatefulWidget {
  const _OrderBuilderDialog({
    required this.menu,
    required this.askCustomerName,
    required this.title,
  });
  final List<MenuItem> menu;
  final bool askCustomerName;
  final String title;

  @override
  State<_OrderBuilderDialog> createState() => _OrderBuilderDialogState();
}

class _OrderBuilderDialogState extends State<_OrderBuilderDialog> {
  final _customer = TextEditingController();
  final Map<String, int> _qty = {};
  final Map<String, TextEditingController> _notes = {};
  final Map<String, Set<String>> _selectedModifiers = {};

  @override
  void dispose() {
    _customer.dispose();
    for (final c in _notes.values) {
      c.dispose();
    }
    super.dispose();
  }

  int get _subtotal {
    var total = 0;
    for (final item in widget.menu) {
      final q = _qty[item.id] ?? 0;
      if (q == 0) continue;
      final ids = _selectedModifiers[item.id] ?? const <String>{};
      final mods = item.modifiers.where((m) => ids.contains(m.id));
      total +=
          (item.priceCents +
              mods.fold<int>(0, (sum, m) => sum + m.priceDeltaCents)) *
          q;
    }
    return total;
  }

  @override
  Widget build(BuildContext context) {
    final available = widget.menu.where((m) => m.available).toList();
    return AlertDialog(
      title: Text(widget.title),
      content: SizedBox(
        width: 620,
        height: 560,
        child: Column(
          children: [
            if (widget.askCustomerName) ...[
              TextField(
                controller: _customer,
                decoration: const InputDecoration(
                  labelText: 'Customer name (optional)',
                ),
              ),
              const SizedBox(height: 12),
            ],
            Expanded(
              child: available.isEmpty
                  ? const Center(child: Text('No available menu items.'))
                  : ListView.separated(
                      itemCount: available.length,
                      separatorBuilder: (_, _) => const Divider(),
                      itemBuilder: (context, index) {
                        final item = available[index];
                        final q = _qty[item.id] ?? 0;
                        _notes.putIfAbsent(item.id, TextEditingController.new);
                        final selected = _selectedModifiers.putIfAbsent(
                          item.id,
                          () => <String>{},
                        );
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        item.name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                                      Text(
                                        '${formatMoney(item.priceCents)} · ${item.description}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ],
                                  ),
                                ),
                                IconButton(
                                  onPressed: q > 0
                                      ? () => setState(
                                          () => _qty[item.id] = q - 1,
                                        )
                                      : null,
                                  icon: const Icon(Icons.remove_circle_outline),
                                ),
                                Text('$q'),
                                IconButton(
                                  onPressed:
                                      q < AppConstants.maxCustomerQuantity
                                      ? () => setState(
                                          () => _qty[item.id] = q + 1,
                                        )
                                      : null,
                                  icon: const Icon(Icons.add_circle_outline),
                                ),
                              ],
                            ),
                            if (q > 0) ...[
                              if (item.modifiers.isNotEmpty)
                                Wrap(
                                  spacing: 6,
                                  children: item.modifiers
                                      .map(
                                        (m) => FilterChip(
                                          selected: selected.contains(m.id),
                                          label: Text(
                                            m.priceDeltaCents == 0
                                                ? m.name
                                                : '${m.name} (+${formatMoney(m.priceDeltaCents)})',
                                          ),
                                          onSelected: (value) => setState(() {
                                            if (value) {
                                              selected.add(m.id);
                                            } else {
                                              selected.remove(m.id);
                                            }
                                          }),
                                        ),
                                      )
                                      .toList(),
                                ),
                              const SizedBox(height: 6),
                              TextField(
                                controller: _notes[item.id],
                                decoration: const InputDecoration(
                                  labelText: 'Kitchen note',
                                  isDense: true,
                                ),
                              ),
                            ],
                          ],
                        );
                      },
                    ),
            ),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Estimated subtotal: ${formatMoney(_subtotal)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _qty.values.fold<int>(0, (a, b) => a + b) == 0
              ? null
              : () {
                  final lines = <CartLine>[];
                  for (final item in widget.menu) {
                    final q = _qty[item.id] ?? 0;
                    if (q <= 0) continue;
                    final ids = _selectedModifiers[item.id] ?? const <String>{};
                    lines.add(
                      CartLine(
                        item: item,
                        quantity: q,
                        notes: _notes[item.id]?.text.trim() ?? '',
                        modifiers: item.modifiers
                            .where((m) => ids.contains(m.id))
                            .toList(),
                      ),
                    );
                  }
                  Navigator.pop(
                    context,
                    StaffOrderDraft(
                      lines: lines,
                      customerName: _customer.text.trim(),
                    ),
                  );
                },
          child: const Text('Create Order'),
        ),
      ],
    );
  }
}
