import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

final _kitchenHistoryProvider = StreamProvider<List<FoodOrder>>((ref) {
  return ref.watch(firestoreProvider).collection('orders').snapshots().map((
    snapshot,
  ) {
    final orders = snapshot.docs.map(FoodOrder.fromDoc).toList();
    orders.sort(
      (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    );
    return orders;
  });
});

class KitchenScreen extends ConsumerWidget {
  const KitchenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(kitchenOrdersProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Kitchen'),
        actions: [
          TextButton.icon(
            onPressed: () => Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => const _KitchenHistoryScreen(),
              ),
            ),
            icon: const Icon(Icons.history),
            label: const Text('History'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: orders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          if (items.isEmpty) {
            return const _KitchenEmptyState();
          }

          return LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 1200
                  ? 3
                  : constraints.maxWidth >= 720
                  ? 2
                  : 1;

              const spacing = 14.0;
              final horizontalPadding = constraints.maxWidth < 600
                  ? 12.0
                  : 18.0;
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
                    Wrap(
                      spacing: spacing,
                      runSpacing: spacing,
                      children: [
                        for (final order in items)
                          SizedBox(
                            width: cardWidth,
                            child: _KitchenOrderCard(order),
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

enum _KitchenHistoryStatusFilter { all, preparing, ready, served, paid, voided }

enum _KitchenHistoryTypeFilter { all, dineIn, takeaway }

enum _KitchenHistoryDateFilter { all, today, yesterday, last7Days, last30Days }

enum _KitchenHistorySort { newest, oldest }

class _KitchenHistoryScreen extends ConsumerStatefulWidget {
  const _KitchenHistoryScreen();

  @override
  ConsumerState<_KitchenHistoryScreen> createState() =>
      _KitchenHistoryScreenState();
}

class _KitchenHistoryScreenState extends ConsumerState<_KitchenHistoryScreen> {
  final _search = TextEditingController();

  _KitchenHistoryStatusFilter _statusFilter = _KitchenHistoryStatusFilter.all;
  _KitchenHistoryTypeFilter _typeFilter = _KitchenHistoryTypeFilter.all;
  _KitchenHistoryDateFilter _dateFilter = _KitchenHistoryDateFilter.all;
  _KitchenHistorySort _sort = _KitchenHistorySort.newest;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final history = ref.watch(_kitchenHistoryProvider);

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        leadingWidth: 48,
        leading: IconButton(
          tooltip: 'Back to Kitchen',
          onPressed: () => Navigator.of(context).pop(),
          icon: const Icon(Icons.arrow_back),
        ),
        titleSpacing: 4,
        title: const Text('Kitchen History'),
      ),
      body: history.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (orders) {
          final baseFiltered = orders
              .where(_matchesSearch)
              .where(_matchesType)
              .where(_matchesDate)
              .toList();

          final statusCounts = <_KitchenHistoryStatusFilter, int>{
            for (final filter in _KitchenHistoryStatusFilter.values)
              filter: filter == _KitchenHistoryStatusFilter.all
                  ? baseFiltered.length
                  : baseFiltered
                        .where((order) => _matchesStatus(order, filter))
                        .length,
          };

          final filtered = baseFiltered
              .where((order) => _matchesStatus(order, _statusFilter))
              .toList();

          filtered.sort((a, b) {
            final aDate = a.createdAt ?? DateTime(0);
            final bDate = b.createdAt ?? DateTime(0);
            return _sort == _KitchenHistorySort.newest
                ? bDate.compareTo(aDate)
                : aDate.compareTo(bDate);
          });

          return LayoutBuilder(
            builder: (context, constraints) {
              const spacing = 14.0;
              const maxContentWidth = 1480.0;
              final horizontalPadding = constraints.maxWidth < 600
                  ? 12.0
                  : 18.0;
              final availableWidth =
                  constraints.maxWidth - (horizontalPadding * 2);
              final contentWidth = availableWidth > maxContentWidth
                  ? maxContentWidth
                  : availableWidth;
              final columns = contentWidth >= 1160
                  ? 3
                  : contentWidth >= 720
                  ? 2
                  : 1;
              final cardWidth =
                  (contentWidth - ((columns - 1) * spacing)) / columns;

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(
                  horizontalPadding,
                  14,
                  horizontalPadding,
                  28,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(
                      maxWidth: maxContentWidth,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _KitchenHistoryControls(
                          search: _search,
                          statusFilter: _statusFilter,
                          statusCounts: statusCounts,
                          typeFilter: _typeFilter,
                          dateFilter: _dateFilter,
                          sort: _sort,
                          onSearchChanged: (_) => setState(() {}),
                          onStatusChanged: (value) =>
                              setState(() => _statusFilter = value),
                          onOpenFilters: _showAdvancedFilters,
                          onClear: _clearFilters,
                          hasActiveFilters: _hasActiveFilters,
                        ),
                        const SizedBox(height: 14),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                _resultLabel(filtered.length),
                                style: Theme.of(context).textTheme.titleSmall
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            Text(
                              _dateFilterLabel(_dateFilter),
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: Theme.of(
                                      context,
                                    ).colorScheme.onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (filtered.isEmpty)
                          _KitchenHistoryEmptyState(
                            hasFilters: _hasActiveFilters,
                            onClear: _clearFilters,
                          )
                        else
                          Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (final order in filtered)
                                SizedBox(
                                  width: cardWidth,
                                  child: _KitchenOrderCard(
                                    order,
                                    readOnly: true,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  bool get _hasActiveFilters =>
      _search.text.trim().isNotEmpty ||
      _statusFilter != _KitchenHistoryStatusFilter.all ||
      _typeFilter != _KitchenHistoryTypeFilter.all ||
      _dateFilter != _KitchenHistoryDateFilter.all ||
      _sort != _KitchenHistorySort.newest;

  void _clearFilters() {
    setState(() {
      _search.clear();
      _statusFilter = _KitchenHistoryStatusFilter.all;
      _typeFilter = _KitchenHistoryTypeFilter.all;
      _dateFilter = _KitchenHistoryDateFilter.all;
      _sort = _KitchenHistorySort.newest;
    });
  }

  Future<void> _showAdvancedFilters() async {
    final selection = await showDialog<_KitchenHistoryFilterSelection>(
      context: context,
      builder: (_) => _KitchenHistoryFilterDialog(
        typeFilter: _typeFilter,
        dateFilter: _dateFilter,
        sort: _sort,
      ),
    );

    if (selection == null || !mounted) return;

    setState(() {
      _typeFilter = selection.typeFilter;
      _dateFilter = selection.dateFilter;
      _sort = selection.sort;
    });
  }

  bool _matchesSearch(FoodOrder order) {
    final query = _search.text.trim().toLowerCase();
    if (query.isEmpty) return true;

    final searchable = <String>[
      order.id,
      prettyEnum(order.source),
      prettyEnum(order.effectiveStatus()),
      if (order.tableNumber != null) 'table ${order.tableNumber}',
      if (order.tableNumber != null) '${order.tableNumber}',
      if (order.originTableNumber != null) 'table ${order.originTableNumber}',
      if (order.takeawayNumber != null) 'takeaway ${order.takeawayNumber}',
      if (order.takeawayNumber != null) '${order.takeawayNumber}',
      if (order.customerName?.trim().isNotEmpty == true)
        order.customerName!.trim(),
      if (order.staffName?.trim().isNotEmpty == true) order.staffName!.trim(),
    ].map((value) => value.toLowerCase()).toList();

    return searchable.any((value) => value.contains(query));
  }

  bool _matchesType(FoodOrder order) {
    return switch (_typeFilter) {
      _KitchenHistoryTypeFilter.all => true,
      _KitchenHistoryTypeFilter.dineIn => order.source != OrderSource.takeaway,
      _KitchenHistoryTypeFilter.takeaway =>
        order.source == OrderSource.takeaway,
    };
  }

  bool _matchesDate(FoodOrder order) {
    if (_dateFilter == _KitchenHistoryDateFilter.all) return true;

    final createdAt = order.createdAt;
    if (createdAt == null) return false;

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final orderDay = DateTime(createdAt.year, createdAt.month, createdAt.day);

    return switch (_dateFilter) {
      _KitchenHistoryDateFilter.all => true,
      _KitchenHistoryDateFilter.today => orderDay == today,
      _KitchenHistoryDateFilter.yesterday =>
        orderDay == today.subtract(const Duration(days: 1)),
      _KitchenHistoryDateFilter.last7Days => !orderDay.isBefore(
        today.subtract(const Duration(days: 6)),
      ),
      _KitchenHistoryDateFilter.last30Days => !orderDay.isBefore(
        today.subtract(const Duration(days: 29)),
      ),
    };
  }

  bool _matchesStatus(FoodOrder order, _KitchenHistoryStatusFilter filter) {
    final status = order.effectiveStatus();

    return switch (filter) {
      _KitchenHistoryStatusFilter.all => true,
      _KitchenHistoryStatusFilter.preparing =>
        status == OrderStatus.reviewing || status == OrderStatus.confirmed,
      _KitchenHistoryStatusFilter.ready => status == OrderStatus.ready,
      _KitchenHistoryStatusFilter.served => status == OrderStatus.served,
      _KitchenHistoryStatusFilter.paid => status == OrderStatus.paid,
      _KitchenHistoryStatusFilter.voided => status == OrderStatus.voided,
    };
  }
}

class _KitchenHistoryControls extends StatelessWidget {
  const _KitchenHistoryControls({
    required this.search,
    required this.statusFilter,
    required this.statusCounts,
    required this.typeFilter,
    required this.dateFilter,
    required this.sort,
    required this.onSearchChanged,
    required this.onStatusChanged,
    required this.onOpenFilters,
    required this.onClear,
    required this.hasActiveFilters,
  });

  final TextEditingController search;
  final _KitchenHistoryStatusFilter statusFilter;
  final Map<_KitchenHistoryStatusFilter, int> statusCounts;
  final _KitchenHistoryTypeFilter typeFilter;
  final _KitchenHistoryDateFilter dateFilter;
  final _KitchenHistorySort sort;
  final ValueChanged<String> onSearchChanged;
  final ValueChanged<_KitchenHistoryStatusFilter> onStatusChanged;
  final VoidCallback onOpenFilters;
  final VoidCallback onClear;
  final bool hasActiveFilters;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final advancedFilterCount =
        (typeFilter == _KitchenHistoryTypeFilter.all ? 0 : 1) +
        (dateFilter == _KitchenHistoryDateFilter.all ? 0 : 1) +
        (sort == _KitchenHistorySort.newest ? 0 : 1);

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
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
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.manage_search_outlined,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Find past kitchen orders',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Search by order, table, takeaway number, customer or staff.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                if (hasActiveFilters)
                  TextButton.icon(
                    onPressed: onClear,
                    icon: const Icon(Icons.filter_alt_off_outlined, size: 18),
                    label: const Text('Clear'),
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              controller: search,
              onChanged: onSearchChanged,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                hintText: 'Search order, table, takeaway, customer or staff',
                suffixIcon: search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          search.clear();
                          onSearchChanged('');
                        },
                        icon: const Icon(Icons.close),
                      ),
              ),
            ),
            const SizedBox(height: 14),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (
                    var i = 0;
                    i < _KitchenHistoryStatusFilter.values.length;
                    i++
                  ) ...[
                    if (i > 0) const SizedBox(width: 8),
                    _HistoryFilterChip(
                      label: _statusFilterLabel(
                        _KitchenHistoryStatusFilter.values[i],
                      ),
                      count:
                          statusCounts[_KitchenHistoryStatusFilter.values[i]] ??
                          0,
                      selected:
                          statusFilter == _KitchenHistoryStatusFilter.values[i],
                      onSelected: () => onStatusChanged(
                        _KitchenHistoryStatusFilter.values[i],
                      ),
                    ),
                  ],
                  const SizedBox(width: 10),
                  Tooltip(
                    message: 'Order type, date and sort',
                    child: IconButton.filledTonal(
                      onPressed: onOpenFilters,
                      icon: Badge(
                        isLabelVisible: advancedFilterCount > 0,
                        label: Text('$advancedFilterCount'),
                        child: const Icon(Icons.tune_rounded),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _KitchenHistoryFilterSelection {
  const _KitchenHistoryFilterSelection({
    required this.typeFilter,
    required this.dateFilter,
    required this.sort,
  });

  final _KitchenHistoryTypeFilter typeFilter;
  final _KitchenHistoryDateFilter dateFilter;
  final _KitchenHistorySort sort;
}

class _KitchenHistoryFilterDialog extends StatefulWidget {
  const _KitchenHistoryFilterDialog({
    required this.typeFilter,
    required this.dateFilter,
    required this.sort,
  });

  final _KitchenHistoryTypeFilter typeFilter;
  final _KitchenHistoryDateFilter dateFilter;
  final _KitchenHistorySort sort;

  @override
  State<_KitchenHistoryFilterDialog> createState() =>
      _KitchenHistoryFilterDialogState();
}

class _KitchenHistoryFilterDialogState
    extends State<_KitchenHistoryFilterDialog> {
  late _KitchenHistoryTypeFilter _typeFilter;
  late _KitchenHistoryDateFilter _dateFilter;
  late _KitchenHistorySort _sort;

  @override
  void initState() {
    super.initState();
    _typeFilter = widget.typeFilter;
    _dateFilter = widget.dateFilter;
    _sort = widget.sort;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return AlertDialog(
      title: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.tune_rounded,
              size: 20,
              color: scheme.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 10),
          const Expanded(child: Text('History filters')),
        ],
      ),
      content: SizedBox(
        width: 430,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<_KitchenHistoryTypeFilter>(
                initialValue: _typeFilter,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Order type',
                  prefixIcon: Icon(Icons.restaurant_outlined),
                ),
                items: const [
                  DropdownMenuItem(
                    value: _KitchenHistoryTypeFilter.all,
                    child: Text('All order types'),
                  ),
                  DropdownMenuItem(
                    value: _KitchenHistoryTypeFilter.dineIn,
                    child: Text('Dine-in'),
                  ),
                  DropdownMenuItem(
                    value: _KitchenHistoryTypeFilter.takeaway,
                    child: Text('Takeaway'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _typeFilter = value);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<_KitchenHistoryDateFilter>(
                initialValue: _dateFilter,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Date',
                  prefixIcon: Icon(Icons.calendar_today_outlined),
                ),
                items: const [
                  DropdownMenuItem(
                    value: _KitchenHistoryDateFilter.all,
                    child: Text('All time'),
                  ),
                  DropdownMenuItem(
                    value: _KitchenHistoryDateFilter.today,
                    child: Text('Today'),
                  ),
                  DropdownMenuItem(
                    value: _KitchenHistoryDateFilter.yesterday,
                    child: Text('Yesterday'),
                  ),
                  DropdownMenuItem(
                    value: _KitchenHistoryDateFilter.last7Days,
                    child: Text('Last 7 days'),
                  ),
                  DropdownMenuItem(
                    value: _KitchenHistoryDateFilter.last30Days,
                    child: Text('Last 30 days'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _dateFilter = value);
                },
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<_KitchenHistorySort>(
                initialValue: _sort,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Sort',
                  prefixIcon: Icon(Icons.swap_vert),
                ),
                items: const [
                  DropdownMenuItem(
                    value: _KitchenHistorySort.newest,
                    child: Text('Newest first'),
                  ),
                  DropdownMenuItem(
                    value: _KitchenHistorySort.oldest,
                    child: Text('Oldest first'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _sort = value);
                },
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () {
            setState(() {
              _typeFilter = _KitchenHistoryTypeFilter.all;
              _dateFilter = _KitchenHistoryDateFilter.all;
              _sort = _KitchenHistorySort.newest;
            });
          },
          child: const Text('Reset'),
        ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(context).pop(
            _KitchenHistoryFilterSelection(
              typeFilter: _typeFilter,
              dateFilter: _dateFilter,
              sort: _sort,
            ),
          ),
          child: const Text('Apply'),
        ),
      ],
    );
  }
}

class _HistoryFilterChip extends StatelessWidget {
  const _HistoryFilterChip({
    required this.label,
    required this.count,
    required this.selected,
    required this.onSelected,
  });

  final String label;
  final int count;
  final bool selected;
  final VoidCallback onSelected;

  @override
  Widget build(BuildContext context) {
    return FilterChip(
      selected: selected,
      onSelected: (_) => onSelected(),
      label: Text('$label · $count'),
      showCheckmark: false,
    );
  }
}

class _KitchenHistoryEmptyState extends StatelessWidget {
  const _KitchenHistoryEmptyState({
    required this.hasFilters,
    required this.onClear,
  });

  final bool hasFilters;
  final VoidCallback onClear;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 46),
        child: Column(
          children: [
            Container(
              width: 62,
              height: 62,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(20),
              ),
              child: Icon(
                Icons.history_toggle_off_outlined,
                size: 32,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'No kitchen history found',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 5),
            Text(
              hasFilters
                  ? 'No orders match the current search and filters.'
                  : 'Completed and historical kitchen orders will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            if (hasFilters) ...[
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: onClear,
                icon: const Icon(Icons.filter_alt_off_outlined),
                label: const Text('Clear filters'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

String _statusFilterLabel(_KitchenHistoryStatusFilter filter) {
  return switch (filter) {
    _KitchenHistoryStatusFilter.all => 'All',
    _KitchenHistoryStatusFilter.preparing => 'Preparing',
    _KitchenHistoryStatusFilter.ready => 'Ready',
    _KitchenHistoryStatusFilter.served => 'Served',
    _KitchenHistoryStatusFilter.paid => 'Paid',
    _KitchenHistoryStatusFilter.voided => 'Voided',
  };
}

String _dateFilterLabel(_KitchenHistoryDateFilter filter) {
  return switch (filter) {
    _KitchenHistoryDateFilter.all => 'All dates',
    _KitchenHistoryDateFilter.today => 'Today',
    _KitchenHistoryDateFilter.yesterday => 'Yesterday',
    _KitchenHistoryDateFilter.last7Days => 'Last 7 days',
    _KitchenHistoryDateFilter.last30Days => 'Last 30 days',
  };
}

String _resultLabel(int count) => count == 1 ? '1 order' : '$count orders';

class _KitchenEmptyState extends StatelessWidget {
  const _KitchenEmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.primaryContainer,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Icon(
                Icons.check_circle_outline,
                size: 38,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Kitchen queue is clear',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'New confirmed orders will appear here automatically.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _KitchenOrderCard extends ConsumerWidget {
  const _KitchenOrderCard(this.order, {this.readOnly = false});

  final FoodOrder order;
  final bool readOnly;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(orderItemsProvider(order.id));
    final effective = order.effectiveStatus();
    final isTakeaway = order.source == OrderSource.takeaway;
    final location = isTakeaway
        ? 'Takeaway #${order.takeawayNumber ?? '-'}'
        : 'Table ${order.tableNumber ?? '-'}';

    final scheme = Theme.of(context).colorScheme;
    final historyMeta = readOnly ? _historyMeta(order) : null;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.fromLTRB(16, 15, 14, 13),
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.55),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: scheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        isTakeaway
                            ? Icons.takeout_dining_outlined
                            : Icons.table_restaurant_outlined,
                        color: scheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 11),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            location,
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Order ${_shortId(order.id)} · ${prettyEnum(order.source)}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                          if (historyMeta != null) ...[
                            const SizedBox(height: 3),
                            Text(
                              historyMeta,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    StatusChip(prettyEnum(effective)),
                  ],
                ),
                if (order.isReviewOpen()) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.schedule_outlined,
                          size: 17,
                          color: scheme.onSecondaryContainer,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Customer review open until '
                            '${TimeOfDay.fromDateTime(order.reviewEndsAt!).format(context)}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: scheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 15),
            child: items.when(
              loading: () => const Padding(
                padding: EdgeInsets.symmetric(vertical: 24),
                child: Center(child: CircularProgressIndicator()),
              ),
              error: (e, _) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Text('$e'),
              ),
              data: (lines) {
                if (lines.isEmpty) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(vertical: 18),
                    child: Text(
                      'No items in this order.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  );
                }

                return Column(
                  children: [
                    for (var i = 0; i < lines.length; i++) ...[
                      _KitchenOrderLine(
                        item: lines[i],
                        readOnly: readOnly,
                        enabled:
                            !readOnly &&
                            (effective == OrderStatus.confirmed ||
                                effective == OrderStatus.ready),
                        onServe: () => _run(
                          context,
                          () => ref
                              .read(orderRepositoryProvider)
                              .markItemServed(order.id, lines[i].id),
                        ),
                      ),
                      if (i != lines.length - 1) const Divider(height: 20),
                    ],
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _run(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  String _shortId(String id) => id.length <= 8 ? id : id.substring(0, 8);

  String? _historyMeta(FoodOrder order) {
    final parts = <String>[];

    if (order.createdAt != null) {
      parts.add(DateFormat('dd MMM yyyy · h:mm a').format(order.createdAt!));
    }

    final customerName = order.customerName?.trim();
    final staffName = order.staffName?.trim();

    if (customerName?.isNotEmpty == true) {
      parts.add(customerName!);
    } else if (staffName?.isNotEmpty == true) {
      parts.add(staffName!);
    }

    return parts.isEmpty ? null : parts.join(' · ');
  }
}

class _KitchenOrderLine extends StatelessWidget {
  const _KitchenOrderLine({
    required this.item,
    required this.enabled,
    required this.onServe,
    this.readOnly = false,
  });

  final OrderItem item;
  final bool enabled;
  final VoidCallback onServe;
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final extras = <String>[
      if (item.modifiers.isNotEmpty)
        item.modifiers.map((modifier) => modifier.name).join(', '),
      if (item.options.isNotEmpty)
        item.options.map((option) => option.name).join(', '),
    ];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '${item.quantity}×',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              color: scheme.onSecondaryContainer,
            ),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (extras.isNotEmpty) ...[
                const SizedBox(height: 4),
                Text(
                  extras.join('\n'),
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
              if (item.notes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.tertiaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.edit_note_outlined,
                        size: 16,
                        color: scheme.onTertiaryContainer,
                      ),
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          item.notes,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: scheme.onTertiaryContainer,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 10),
        if (item.served)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.check_circle,
                  size: 17,
                  color: scheme.onPrimaryContainer,
                ),
                const SizedBox(width: 5),
                Text(
                  'Served',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          )
        else if (!readOnly)
          FilledButton.tonalIcon(
            onPressed: enabled ? onServe : null,
            icon: const Icon(Icons.room_service_outlined, size: 18),
            label: const Text('Serve'),
          ),
      ],
    );
  }
}
