import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class WasteScreen extends ConsumerStatefulWidget {
  const WasteScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  ConsumerState<WasteScreen> createState() => _WasteScreenState();
}

class _WasteScreenState extends ConsumerState<WasteScreen> {
  final search = TextEditingController();
  WasteReason? reasonFilter;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final waste = ref.watch(wasteRecordsProvider);
    final inventory = ref.watch(inventoryProvider);
    final staff = ref.watch(staffSessionProvider);

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text('Waste & Spoilage')),
      body: waste.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => inventory.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (inventoryItems) {
            final q = search.text.trim().toLowerCase();
            final filtered = items.where((record) {
              final matchesSearch =
                  q.isEmpty ||
                  record.itemName.toLowerCase().contains(q) ||
                  record.notes.toLowerCase().contains(q) ||
                  record.staffName.toLowerCase().contains(q);
              final matchesReason =
                  reasonFilter == null || record.reason == reasonFilter;
              return matchesSearch && matchesReason;
            }).toList();
            final totalLoss = items.fold<int>(
              0,
              (sum, record) => sum + record.totalCostCents,
            );

            return LayoutBuilder(
              builder: (context, constraints) {
                final horizontalPadding = constraints.maxWidth < 600
                    ? 12.0
                    : 18.0;
                final columns = constraints.maxWidth >= 1180
                    ? 3
                    : constraints.maxWidth >= 760
                    ? 2
                    : 1;
                const spacing = 12.0;
                final contentWidth =
                    constraints.maxWidth - (horizontalPadding * 2);
                final cardWidth =
                    (contentWidth - ((columns - 1) * spacing)) / columns;

                return SingleChildScrollView(
                  padding: EdgeInsets.fromLTRB(
                    horizontalPadding,
                    16,
                    horizontalPadding,
                    28,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _WasteSummary(count: items.length, totalLoss: totalLoss),
                      const SizedBox(height: 16),
                      _WasteFilters(
                        search: search,
                        reason: reasonFilter,
                        onSearchChanged: () => setState(() {}),
                        onReasonChanged: (value) =>
                            setState(() => reasonFilter = value),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Waste Records',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: staff == null || inventoryItems.isEmpty
                                ? null
                                : () => _add(context, inventoryItems, staff),
                            icon: const Icon(Icons.add),
                            label: const Text('Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (filtered.isEmpty)
                        const _WasteEmptyState()
                      else
                        Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: [
                            for (final record in filtered)
                              SizedBox(
                                width: cardWidth,
                                child: _WasteCard(record: record),
                              ),
                          ],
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

  Future<void> _add(
    BuildContext context,
    List<InventoryItem> inventory,
    StaffMember staff,
  ) async {
    final result = await showDialog<_WasteDraft>(
      context: context,
      builder: (_) => _WasteDialog(inventory: inventory),
    );
    if (result == null || !context.mounted) return;
    final item = inventory.firstWhere(
      (inventoryItem) => inventoryItem.id == result.inventoryItemId,
    );
    try {
      await ref
          .read(operationsRepositoryProvider)
          .recordWaste(
            item: item,
            quantity: result.quantity,
            reason: result.reason,
            notes: result.notes,
            staff: staff,
          );
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _WasteSummary extends StatelessWidget {
  const _WasteSummary({required this.count, required this.totalLoss});
  final int count;
  final int totalLoss;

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
                child: Icon(Icons.delete_outline, color: scheme.onPrimary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Waste Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$count waste record${count == 1 ? '' : 's'}',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );
          final loss = Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(14),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  formatMoney(totalLoss),
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  'Estimated loss',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [title, const SizedBox(height: 14), loss],
            );
          }
          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 24),
              Expanded(flex: 2, child: loss),
            ],
          );
        },
      ),
    );
  }
}

class _WasteFilters extends StatelessWidget {
  const _WasteFilters({
    required this.search,
    required this.reason,
    required this.onSearchChanged,
    required this.onReasonChanged,
  });

  final TextEditingController search;
  final WasteReason? reason;
  final VoidCallback onSearchChanged;
  final ValueChanged<WasteReason?> onReasonChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchBox = TextField(
          controller: search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Search waste records',
            hintText: 'Inventory item, note or staff',
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      search.clear();
                      onSearchChanged();
                    },
                    icon: const Icon(Icons.clear),
                  ),
          ),
          onChanged: (_) => onSearchChanged(),
        );
        final filterBox = DropdownButtonFormField<WasteReason?>(
          initialValue: reason,
          decoration: const InputDecoration(labelText: 'Reason'),
          items: [
            const DropdownMenuItem<WasteReason?>(
              value: null,
              child: Text('All'),
            ),
            ...WasteReason.values.map(
              (value) => DropdownMenuItem<WasteReason?>(
                value: value,
                child: Text(prettyEnum(value)),
              ),
            ),
          ],
          onChanged: onReasonChanged,
        );
        if (constraints.maxWidth < 700) {
          return Column(
            children: [searchBox, const SizedBox(height: 10), filterBox],
          );
        }
        return Row(
          children: [
            Expanded(child: searchBox),
            const SizedBox(width: 10),
            SizedBox(width: 220, child: filterBox),
          ],
        );
      },
    );
  }
}

class _WasteCard extends StatelessWidget {
  const _WasteCard({required this.record});
  final WasteRecord record;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.delete_outline),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        record.itemName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      Text(
                        '${record.quantity} ${record.unit}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: scheme.error,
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
                    color: scheme.errorContainer,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    prettyEnum(record.reason),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            _WasteInfoRow(
              label: 'Loss',
              value: formatMoney(record.totalCostCents),
            ),
            const SizedBox(height: 7),
            _WasteInfoRow(label: 'Staff', value: record.staffName),
            const SizedBox(height: 7),
            _WasteInfoRow(
              label: 'Time',
              value: DateFormat.yMMMd().add_jm().format(record.createdAt),
            ),
            if (record.notes.trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(record.notes),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _WasteInfoRow extends StatelessWidget {
  const _WasteInfoRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 58,
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      Expanded(child: Text(value)),
    ],
  );
}

class _WasteDialog extends StatefulWidget {
  const _WasteDialog({required this.inventory});
  final List<InventoryItem> inventory;

  @override
  State<_WasteDialog> createState() => _WasteDialogState();
}

class _WasteDialogState extends State<_WasteDialog> {
  String? inventoryItemId;
  WasteReason reason = WasteReason.spoilage;
  final quantity = TextEditingController();
  final notes = TextEditingController();

  @override
  void dispose() {
    quantity.dispose();
    notes.dispose();
    super.dispose();
  }

  double? get _quantity {
    final value = double.tryParse(quantity.text.trim());
    return value != null && value > 0 ? value : null;
  }

  bool get _canSave => inventoryItemId != null && _quantity != null;

  @override
  Widget build(BuildContext context) {
    final selected = widget.inventory
        .where((item) => item.id == inventoryItemId)
        .firstOrNull;

    return AlertDialog(
      title: const Text('Record waste / spoilage'),
      content: SizedBox(
        width: 500,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<String>(
              initialValue: inventoryItemId,
              isExpanded: true,
              decoration: const InputDecoration(labelText: 'Inventory item'),
              items: widget.inventory
                  .map(
                    (item) => DropdownMenuItem(
                      value: item.id,
                      child: Text(
                        '${item.name} · ${item.quantity} ${item.unit}',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => inventoryItemId = value),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: quantity,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: selected == null
                    ? 'Quantity'
                    : 'Quantity (${selected.unit})',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<WasteReason>(
              initialValue: reason,
              decoration: const InputDecoration(labelText: 'Reason'),
              items: WasteReason.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(prettyEnum(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value != null) setState(() => reason = value);
              },
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notes,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Notes (optional)'),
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
                  _WasteDraft(
                    inventoryItemId: inventoryItemId!,
                    quantity: _quantity!,
                    reason: reason,
                    notes: notes.text.trim(),
                  ),
                )
              : null,
          child: const Text('Record Waste'),
        ),
      ],
    );
  }
}

class _WasteDraft {
  const _WasteDraft({
    required this.inventoryItemId,
    required this.quantity,
    required this.reason,
    required this.notes,
  });
  final String inventoryItemId;
  final double quantity;
  final WasteReason reason;
  final String notes;
}

class _WasteEmptyState extends StatelessWidget {
  const _WasteEmptyState();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(Icons.delete_outline, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            'No waste records found',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Spoilage, expiry, preparation waste and other losses will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
