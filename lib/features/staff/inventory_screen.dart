import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

enum _InventoryFilter { all, lowStock, healthy }

class InventoryScreen extends ConsumerStatefulWidget {
  const InventoryScreen({super.key});

  @override
  ConsumerState<InventoryScreen> createState() => _InventoryScreenState();
}

class _InventoryScreenState extends ConsumerState<InventoryScreen> {
  final search = TextEditingController();
  _InventoryFilter filter = _InventoryFilter.all;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final inventory = ref.watch(inventoryProvider);
    final staff = ref.watch(staffSessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Inventory')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.add),
        label: const Text('Item'),
      ),
      body: inventory.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final q = search.text.trim().toLowerCase();
          final filtered = items.where((item) {
            final matchesSearch =
                q.isEmpty ||
                item.name.toLowerCase().contains(q) ||
                item.unit.toLowerCase().contains(q);
            final matchesFilter = switch (filter) {
              _InventoryFilter.all => true,
              _InventoryFilter.lowStock => item.isLowStock,
              _InventoryFilter.healthy => !item.isLowStock,
            };
            return matchesSearch && matchesFilter;
          }).toList();
          final totalValue = items.fold<int>(
            0,
            (sum, i) => sum + i.stockValueCents,
          );
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  SizedBox(
                    width: 360,
                    child: TextField(
                      controller: search,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Search item or unit',
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                  ),
                  DropdownButton<_InventoryFilter>(
                    value: filter,
                    items: _InventoryFilter.values
                        .map(
                          (v) => DropdownMenuItem(
                            value: v,
                            child: Text(prettyEnum(v)),
                          ),
                        )
                        .toList(),
                    onChanged: (v) => setState(() => filter = v ?? filter),
                  ),
                  Chip(label: Text('Stock value ${formatMoney(totalValue)}')),
                  Chip(
                    label: Text(
                      '${items.where((i) => i.isLowStock).length} low stock',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (filtered.isEmpty)
                const Text('No inventory items match the current filters.'),
              for (final item in filtered)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: Icon(
                      item.isLowStock
                          ? Icons.warning_amber
                          : Icons.inventory_2_outlined,
                    ),
                    title: Text(item.name),
                    subtitle: Text(
                      '${item.quantity} ${item.unit} · threshold ${item.lowStockThreshold} · unit cost ${formatMoney(item.costPerUnitCents)} · value ${formatMoney(item.stockValueCents)}',
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'edit') return _edit(context, item);
                        if (value == 'delete') {
                          try {
                            await ref
                                .read(operationsRepositoryProvider)
                                .deleteInventoryItem(item.id);
                          } catch (e) {
                            if (context.mounted) await showError(context, e);
                          }
                          return;
                        }
                        if ((value == 'in' || value == 'out') &&
                            staff != null) {
                          await _adjust(context, item, staff, value == 'in');
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'in', child: Text('Stock In')),
                        PopupMenuItem(value: 'out', child: Text('Stock Out')),
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, InventoryItem? existing) async {
    final result = await showDialog<InventoryItem>(
      context: context,
      builder: (_) => _InventoryDialog(existing),
    );
    if (result == null || !context.mounted) return;
    try {
      await ref.read(operationsRepositoryProvider).saveInventoryItem(result);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _adjust(
    BuildContext context,
    InventoryItem item,
    StaffMember staff,
    bool stockIn,
  ) async {
    final quantity = await askText(
      context,
      title: stockIn ? 'Stock In · ${item.name}' : 'Stock Out · ${item.name}',
      label: 'Quantity',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
    if (quantity == null || !context.mounted) return;
    final reason = await askText(
      context,
      title: 'Movement reason',
      label: 'Reason (delivery, waste, correction…)',
    );
    if (reason == null || !context.mounted) return;
    try {
      await ref
          .read(operationsRepositoryProvider)
          .adjustInventory(
            item: item,
            quantity: double.tryParse(quantity) ?? 0,
            stockIn: stockIn,
            reason: reason,
            staff: staff,
          );
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _InventoryDialog extends StatefulWidget {
  const _InventoryDialog(this.existing);
  final InventoryItem? existing;

  @override
  State<_InventoryDialog> createState() => _InventoryDialogState();
}

class _InventoryDialogState extends State<_InventoryDialog> {
  late final TextEditingController name;
  late final TextEditingController unit;
  late final TextEditingController quantity;
  late final TextEditingController threshold;
  late final TextEditingController cost;

  @override
  void initState() {
    super.initState();
    final i = widget.existing;
    name = TextEditingController(text: i?.name ?? '');
    unit = TextEditingController(text: i?.unit ?? 'kg');
    quantity = TextEditingController(text: '${i?.quantity ?? 0}');
    threshold = TextEditingController(text: '${i?.lowStockThreshold ?? 0}');
    cost = TextEditingController(
      text: i == null ? '0.00' : (i.costPerUnitCents / 100).toStringAsFixed(2),
    );
  }

  @override
  void dispose() {
    name.dispose();
    unit.dispose();
    quantity.dispose();
    threshold.dispose();
    cost.dispose();
    super.dispose();
  }

  double? get _quantityValue => double.tryParse(quantity.text.trim());
  double? get _thresholdValue => double.tryParse(threshold.text.trim());
  int? get _costCents {
    final parsed = double.tryParse(cost.text.trim());
    if (parsed == null || parsed < 0) return null;
    return (parsed * 100).round();
  }

  bool get _hasValidInput =>
      name.text.trim().isNotEmpty &&
      unit.text.trim().isNotEmpty &&
      _quantityValue != null &&
      _quantityValue! >= 0 &&
      _thresholdValue != null &&
      _thresholdValue! >= 0 &&
      _costCents != null;

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _hasValidInput;
    return existing.name.trim() != name.text.trim() ||
        existing.unit.trim() != unit.text.trim() ||
        existing.quantity != _quantityValue ||
        existing.lowStockThreshold != _thresholdValue ||
        existing.costPerUnitCents != _costCents;
  }

  bool get _canSave => _hasValidInput && _hasChanges;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null ? 'New inventory item' : 'Edit inventory item',
    ),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Name'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: unit,
            decoration: const InputDecoration(labelText: 'Unit of measure'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Quantity on hand'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: threshold,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Low-stock threshold'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: cost,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Cost per unit (MYR)'),
            onChanged: (_) => setState(() {}),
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
        onPressed: _canSave
            ? () => Navigator.pop(
                context,
                InventoryItem(
                  id: widget.existing?.id ?? '',
                  name: name.text.trim(),
                  unit: unit.text.trim(),
                  quantity: _quantityValue!,
                  lowStockThreshold: _thresholdValue!,
                  costPerUnitCents: _costCents!,
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}
