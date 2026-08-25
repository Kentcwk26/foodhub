import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

enum _InventoryFilter { all, lowStock, healthy }

class InventoryItemsTab extends ConsumerStatefulWidget {
  const InventoryItemsTab({super.key});

  @override
  ConsumerState<InventoryItemsTab> createState() => _InventoryItemsTabState();
}

class _InventoryItemsTabState extends ConsumerState<InventoryItemsTab> {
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
    final suppliers = ref.watch(suppliersProvider);
    final staff = ref.watch(staffSessionProvider);

    return Scaffold(
      body: inventory.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => suppliers.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (supplierItems) {
            final supplierById = {
              for (final supplier in supplierItems) supplier.id: supplier,
            };
            final q = search.text.trim().toLowerCase();
            final filtered = items.where((item) {
              final supplierName =
                  supplierById[item.supplierId]?.name.toLowerCase() ?? '';
              final matchesSearch =
                  q.isEmpty ||
                  item.name.toLowerCase().contains(q) ||
                  item.unit.toLowerCase().contains(q) ||
                  supplierName.contains(q);
              final matchesFilter = switch (filter) {
                _InventoryFilter.all => true,
                _InventoryFilter.lowStock => item.isLowStock,
                _InventoryFilter.healthy => !item.isLowStock,
              };
              return matchesSearch && matchesFilter;
            }).toList();

            final totalValue = items.fold<int>(
              0,
              (sum, item) => sum + item.stockValueCents,
            );
            final lowStockCount = items.where((item) => item.isLowStock).length;

            return LayoutBuilder(
              builder: (context, constraints) {
                final horizontalPadding = constraints.maxWidth < 600
                    ? 12.0
                    : 18.0;
                const spacing = 12.0;
                final contentWidth =
                    constraints.maxWidth - (horizontalPadding * 2);
                final cardWidth = constraints.maxWidth >= 1180
                    ? 360.0
                    : constraints.maxWidth >= 760
                    ? 340.0
                    : (contentWidth * 0.90).clamp(280.0, 360.0).toDouble();

                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    16,
                    horizontalPadding,
                    88,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _InventorySummary(
                        itemCount: items.length,
                        lowStockCount: lowStockCount,
                        totalValue: totalValue,
                      ),
                      const SizedBox(height: 16),
                      _InventoryFilters(
                        search: search,
                        filter: filter,
                        onSearchChanged: () => setState(() {}),
                        onFilterChanged: (value) =>
                            setState(() => filter = value),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Inventory Items',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: suppliers.hasValue
                                ? () => _edit(
                                    context,
                                    null,
                                    suppliers.requireValue,
                                  )
                                : null,
                            icon: const Icon(Icons.add),
                            label: const Text('Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (filtered.isEmpty)
                        const _InventoryEmptyState()
                      else
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (
                                var index = 0;
                                index < filtered.length;
                                index++
                              ) ...[
                                SizedBox(
                                  width: cardWidth,
                                  child: _InventoryCard(
                                    item: filtered[index],
                                    supplierName:
                                        supplierById[filtered[index].supplierId]
                                            ?.name,
                                    staffAvailable: staff != null,
                                    onStockIn: staff == null
                                        ? null
                                        : () => _adjust(
                                            context,
                                            filtered[index],
                                            staff,
                                            true,
                                          ),
                                    onStockOut: staff == null
                                        ? null
                                        : () => _adjust(
                                            context,
                                            filtered[index],
                                            staff,
                                            false,
                                          ),
                                    onEdit: () => _edit(
                                      context,
                                      filtered[index],
                                      supplierItems,
                                    ),
                                    onDelete: () async {
                                      try {
                                        await ref
                                            .read(operationsRepositoryProvider)
                                            .deleteInventoryItem(
                                              filtered[index].id,
                                            );
                                      } catch (e) {
                                        if (context.mounted) {
                                          await showError(context, e);
                                        }
                                      }
                                    },
                                  ),
                                ),
                                if (index != filtered.length - 1)
                                  const SizedBox(width: spacing),
                              ],
                            ],
                          ),
                        ),
                    ],
                  ),
                );
              },
            );
          },
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    InventoryItem? existing,
    List<Supplier> suppliers,
  ) async {
    final result = await showDialog<InventoryItem>(
      context: context,
      builder: (_) => _InventoryDialog(existing, suppliers: suppliers),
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

class _InventorySummary extends StatelessWidget {
  const _InventorySummary({
    required this.itemCount,
    required this.lowStockCount,
    required this.totalValue,
  });

  final int itemCount;
  final int lowStockCount;
  final int totalValue;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 700;

          final title = Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.inventory_2_outlined,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Inventory Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$itemCount inventory item${itemCount == 1 ? '' : 's'} tracked',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );

          final metrics = [
            _InventoryMetric(
              label: 'Items',
              value: '$itemCount',
              icon: Icons.category_outlined,
            ),
            _InventoryMetric(
              label: 'Low stock',
              value: '$lowStockCount',
              icon: Icons.warning_amber_outlined,
            ),
            _InventoryMetric(
              label: 'Stock value',
              value: formatMoney(totalValue),
              icon: Icons.account_balance_wallet_outlined,
            ),
          ];

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                metrics[0],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: metrics[1]),
                    const SizedBox(width: 8),
                    Expanded(child: metrics[2]),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 24),
              for (var i = 0; i < metrics.length; i++) ...[
                Expanded(flex: 2, child: metrics[i]),
                if (i != metrics.length - 1) const SizedBox(width: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _InventoryMetric extends StatelessWidget {
  const _InventoryMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _InventoryFilters extends StatelessWidget {
  const _InventoryFilters({
    required this.search,
    required this.filter,
    required this.onSearchChanged,
    required this.onFilterChanged,
  });

  final TextEditingController search;
  final _InventoryFilter filter;
  final VoidCallback onSearchChanged;
  final ValueChanged<_InventoryFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchBox = TextField(
          controller: search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Search inventory',
            hintText: 'Item name or unit',
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    tooltip: 'Clear search',
                    onPressed: () {
                      search.clear();
                      onSearchChanged();
                    },
                    icon: const Icon(Icons.clear),
                  ),
          ),
          onChanged: (_) => onSearchChanged(),
        );

        final filterBox = DropdownButtonFormField<_InventoryFilter>(
          initialValue: filter,
          decoration: const InputDecoration(labelText: 'Stock status'),
          items: _InventoryFilter.values
              .map(
                (value) => DropdownMenuItem(
                  value: value,
                  child: Text(prettyEnum(value)),
                ),
              )
              .toList(),
          onChanged: (value) {
            if (value != null) onFilterChanged(value);
          },
        );

        final filterWidth = constraints.maxWidth < 700 ? 170.0 : 220.0;

        return Row(
          children: [
            Expanded(child: searchBox),
            const SizedBox(width: 10),
            SizedBox(width: filterWidth, child: filterBox),
          ],
        );
      },
    );
  }
}

class _InventoryCard extends StatelessWidget {
  const _InventoryCard({
    required this.item,
    required this.supplierName,
    required this.staffAvailable,
    required this.onStockIn,
    required this.onStockOut,
    required this.onEdit,
    required this.onDelete,
  });

  final InventoryItem item;
  final String? supplierName;
  final bool staffAvailable;
  final VoidCallback? onStockIn;
  final VoidCallback? onStockOut;
  final VoidCallback onEdit;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = item.isLowStock
        ? scheme.errorContainer
        : scheme.primaryContainer;
    final statusText = item.isLowStock ? 'Low stock' : 'Healthy';

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    item.isLowStock
                        ? Icons.warning_amber_outlined
                        : Icons.inventory_2_outlined,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        item.name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${item.quantity} ${item.unit}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: item.isLowStock
                              ? scheme.error
                              : scheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    statusText,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _InventoryInfoRow(
              label: 'Supplier',
              value: supplierName?.trim().isNotEmpty == true
                  ? supplierName!
                  : 'Not assigned',
            ),
            const SizedBox(height: 7),
            _InventoryInfoRow(
              label: 'Low-stock threshold',
              value: '${item.lowStockThreshold} ${item.unit}',
            ),
            const SizedBox(height: 7),
            _InventoryInfoRow(
              label: 'Cost per unit',
              value: formatMoney(item.costPerUnitCents),
            ),
            const SizedBox(height: 7),
            _InventoryInfoRow(
              label: 'Stock value',
              value: formatMoney(item.stockValueCents),
              strong: true,
            ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: staffAvailable ? onStockIn : null,
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Stock In'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: staffAvailable ? onStockOut : null,
                    icon: const Icon(Icons.remove, size: 18),
                    label: const Text('Stock Out'),
                  ),
                ),
                const SizedBox(width: 4),
                PopupMenuButton<String>(
                  tooltip: 'More actions',
                  onSelected: (value) async {
                    if (value == 'edit') {
                      onEdit();
                    } else if (value == 'delete') {
                      await onDelete();
                    }
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _InventoryInfoRow extends StatelessWidget {
  const _InventoryInfoRow({
    required this.label,
    required this.value,
    this.strong = false,
  });

  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      Expanded(
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      Text(
        value,
        style: strong ? const TextStyle(fontWeight: FontWeight.w800) : null,
      ),
    ],
  );
}

class _InventoryEmptyState extends StatelessWidget {
  const _InventoryEmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(
            Icons.inventory_2_outlined,
            size: 48,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No inventory items found',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Try changing the search or stock filter.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _InventoryDialog extends StatefulWidget {
  const _InventoryDialog(this.existing, {required this.suppliers});

  final InventoryItem? existing;
  final List<Supplier> suppliers;

  @override
  State<_InventoryDialog> createState() => _InventoryDialogState();
}

class _InventoryDialogState extends State<_InventoryDialog> {
  late final TextEditingController name;
  late final TextEditingController unit;
  late final TextEditingController quantity;
  late final TextEditingController threshold;
  late final TextEditingController cost;
  String? supplierId;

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
    supplierId = i?.supplierId;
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
        existing.costPerUnitCents != _costCents ||
        existing.supplierId != supplierId;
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
          DropdownButtonFormField<String?>(
            initialValue: supplierId,
            decoration: const InputDecoration(labelText: 'Supplier'),
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Text('No supplier'),
              ),
              ...widget.suppliers.map(
                (supplier) => DropdownMenuItem<String?>(
                  value: supplier.id,
                  child: Text(supplier.name),
                ),
              ),
            ],
            onChanged: (value) => setState(() => supplierId = value),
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
                  supplierId: supplierId,
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}
