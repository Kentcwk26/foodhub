import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/models/models.dart';
import '../../providers/providers.dart';

enum _MovementFilter { all, stockIn, stockOut, waste }

class StockMovementsScreen extends ConsumerStatefulWidget {
  const StockMovementsScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  ConsumerState<StockMovementsScreen> createState() =>
      _StockMovementsScreenState();
}

class _StockMovementsScreenState extends ConsumerState<StockMovementsScreen> {
  final search = TextEditingController();
  _MovementFilter filter = _MovementFilter.all;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final movements = ref.watch(inventoryMovementsProvider);

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text('Stock Movements')),
      body: movements.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final q = search.text.trim().toLowerCase();
          final filtered = items.where((movement) {
            final matchesSearch =
                q.isEmpty ||
                movement.itemName.toLowerCase().contains(q) ||
                movement.reason.toLowerCase().contains(q) ||
                movement.staffName.toLowerCase().contains(q) ||
                (movement.supplierName ?? '').toLowerCase().contains(q);
            final matchesFilter = switch (filter) {
              _MovementFilter.all => true,
              _MovementFilter.stockIn => movement.type == 'stockIn',
              _MovementFilter.stockOut => movement.type == 'stockOut',
              _MovementFilter.waste => movement.type == 'waste',
            };
            return matchesSearch && matchesFilter;
          }).toList();

          final stockInCount = items.where((m) => m.type == 'stockIn').length;
          final stockOutCount = items.where((m) => m.type == 'stockOut').length;
          final wasteCount = items.where((m) => m.type == 'waste').length;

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
                    _MovementSummary(
                      total: items.length,
                      stockIn: stockInCount,
                      stockOut: stockOutCount,
                      waste: wasteCount,
                    ),
                    const SizedBox(height: 16),
                    _MovementFilters(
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
                            'Movement History',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          '${filtered.length} shown',
                          style: TextStyle(
                            color: Theme.of(
                              context,
                            ).colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      const _MovementEmptyState()
                    else
                      Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final movement in filtered)
                            SizedBox(
                              width: cardWidth,
                              child: _MovementCard(movement: movement),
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
    );
  }
}

class _MovementSummary extends StatelessWidget {
  const _MovementSummary({
    required this.total,
    required this.stockIn,
    required this.stockOut,
    required this.waste,
  });

  final int total;
  final int stockIn;
  final int stockOut;
  final int waste;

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
          final compact = constraints.maxWidth < 720;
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
                child: Icon(Icons.swap_vert, color: scheme.onPrimary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Stock Movement Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$total movement${total == 1 ? '' : 's'} recorded',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );

          final metrics = [
            _MovementMetric(
              label: 'Stock In',
              value: '$stockIn',
              icon: Icons.add,
            ),
            _MovementMetric(
              label: 'Stock Out',
              value: '$stockOut',
              icon: Icons.remove,
            ),
            _MovementMetric(
              label: 'Waste',
              value: '$waste',
              icon: Icons.delete_outline,
            ),
          ];

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (var i = 0; i < metrics.length; i++) ...[
                      Expanded(child: metrics[i]),
                      if (i != metrics.length - 1) const SizedBox(width: 8),
                    ],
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

class _MovementMetric extends StatelessWidget {
  const _MovementMetric({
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
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(label, style: Theme.of(context).textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MovementFilters extends StatelessWidget {
  const _MovementFilters({
    required this.search,
    required this.filter,
    required this.onSearchChanged,
    required this.onFilterChanged,
  });

  final TextEditingController search;
  final _MovementFilter filter;
  final VoidCallback onSearchChanged;
  final ValueChanged<_MovementFilter> onFilterChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchBox = TextField(
          controller: search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Search movements',
            hintText: 'Item, reason, staff or supplier',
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

        final filterBox = DropdownButtonFormField<_MovementFilter>(
          initialValue: filter,
          decoration: const InputDecoration(labelText: 'Movement type'),
          items: const [
            DropdownMenuItem(value: _MovementFilter.all, child: Text('All')),
            DropdownMenuItem(
              value: _MovementFilter.stockIn,
              child: Text('Stock In'),
            ),
            DropdownMenuItem(
              value: _MovementFilter.stockOut,
              child: Text('Stock Out'),
            ),
            DropdownMenuItem(
              value: _MovementFilter.waste,
              child: Text('Waste'),
            ),
          ],
          onChanged: (value) {
            if (value != null) onFilterChanged(value);
          },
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

class _MovementCard extends StatelessWidget {
  const _MovementCard({required this.movement});
  final InventoryMovement movement;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final type = _displayType(movement.type);
    final positive = movement.type == 'stockIn';
    final waste = movement.type == 'waste';
    final icon = positive
        ? Icons.add_circle_outline
        : waste
        ? Icons.delete_outline
        : Icons.remove_circle_outline;
    final background = positive
        ? scheme.primaryContainer
        : waste
        ? scheme.errorContainer
        : scheme.secondaryContainer;

    return Card(
      margin: EdgeInsets.zero,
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
                    color: background,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(icon),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        movement.itemName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${positive ? '+' : '-'}${movement.quantity}${movement.unit.trim().isEmpty ? '' : ' ${movement.unit}'}',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: positive ? scheme.primary : scheme.error,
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
                    color: background,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    type,
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            _MovementInfoRow(
              label: 'Reason',
              value: _displayReason(movement.reason),
            ),
            const SizedBox(height: 7),
            _MovementInfoRow(label: 'Staff', value: movement.staffName),
            if (movement.supplierName?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 7),
              _MovementInfoRow(
                label: 'Supplier',
                value: movement.supplierName!,
              ),
            ],
            const SizedBox(height: 7),
            _MovementInfoRow(
              label: 'Time',
              value: DateFormat.yMMMd().add_jm().format(movement.createdAt),
            ),
            if (movement.source?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 7),
              _MovementInfoRow(
                label: 'Source',
                value: _displaySource(movement.source!),
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _displayType(String value) => switch (value) {
    'stockIn' => 'Stock In',
    'stockOut' => 'Stock Out',
    'waste' => 'Waste',
    _ => value,
  };

  String _displaySource(String value) => switch (value) {
    'purchaseOrder' => 'Purchase Order',
    'manual' => 'Manual Adjustment',
    'waste' => 'Waste & Spoilage',
    _ => value,
  };

  String _displayReason(String value) {
    if (value == 'staffMeal') return 'Staff Meal';
    if (value.isEmpty) return '—';
    final spaced = value.replaceAllMapped(
      RegExp(r'([A-Z])'),
      (match) => ' ${match.group(1)}',
    );
    return '${spaced[0].toUpperCase()}${spaced.substring(1)}';
  }
}

class _MovementInfoRow extends StatelessWidget {
  const _MovementInfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      SizedBox(
        width: 70,
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      Expanded(child: Text(value.trim().isEmpty ? '—' : value)),
    ],
  );
}

class _MovementEmptyState extends StatelessWidget {
  const _MovementEmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(Icons.swap_vert, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            'No stock movements found',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Stock In, Stock Out, purchase receipts and waste will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
