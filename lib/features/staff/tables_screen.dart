import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'order_builder_dialog.dart';
import 'reservations_screen.dart';
import 'staff_helpers.dart';

class TablesScreen extends ConsumerStatefulWidget {
  const TablesScreen({super.key});

  @override
  ConsumerState<TablesScreen> createState() => _TablesScreenState();
}

enum _TableFilter { all, available, occupied, reserved, unavailable }

class _TablesScreenState extends ConsumerState<TablesScreen> {
  final search = TextEditingController();
  _TableFilter filter = _TableFilter.all;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tables = ref.watch(tablesProvider);
    final reservations = ref.watch(reservationsProvider);
    final canSeed = tables.hasValue && (tables.value?.isEmpty ?? false);
    final menu = ref.watch(availableMenuItemsProvider).value;
    final categories =
        ref.watch(menuCategoriesProvider).value ?? const <MenuCategory>[];
    final staff = ref.watch(staffSessionProvider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tables'),
        actions: [
          if (canSeed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: context.isCompact
                  ? IconButton(
                      tooltip: 'Seed 12 tables',
                      onPressed: () => _seed(context, ref),
                      icon: const Icon(Icons.auto_awesome),
                    )
                  : TextButton.icon(
                      onPressed: () => _seed(context, ref),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Seed 12 tables'),
                    ),
            ),
        ],
      ),
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      floatingActionButton: FloatingActionButton.extended(
        tooltip: 'New takeaway order',
        onPressed: menu == null || staff == null
            ? null
            : () => _openTakeawayOrder(
                context,
                ref,
                menu: menu,
                categories: categories,
                staff: staff,
              ),
        icon: const Icon(Icons.takeout_dining_outlined),
        label: const Text('Takeaway'),
      ),
      body: tables.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _TableError(message: 'Could not load tables: $e'),
        data: (items) {
          if (items.isEmpty) {
            return _EmptyTables(onSeed: () => _seed(context, ref));
          }

          final reservationItems = reservations.value ?? const <Reservation>[];
          final views = <_TableViewData>[];

          for (final table in items) {
            final reservation = _findReservationForTable(
              table,
              reservationItems,
            );
            final ordersAsync = ref.watch(tableOrdersProvider(table.id));
            final allOrders = ordersAsync.value ?? const <FoodOrder>[];
            final activeOrders = allOrders
                .where(
                  (order) =>
                      order.status != OrderStatus.paid &&
                      order.status != OrderStatus.voided,
                )
                .toList()
              ..sort(
                (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
                  a.createdAt ?? DateTime(0),
                ),
              );

            final latestOrder = activeOrders.isEmpty ? null : activeOrders.first;
            final state = _visualStateFor(
              table: table,
              reservation: reservation,
              hasActiveOrder: latestOrder != null,
            );

            views.add(
              _TableViewData(
                table: table,
                reservation: reservation,
                latestOrder: latestOrder,
                visualState: state,
              ),
            );
          }

          final counts = <_TableVisualState, int>{
            for (final state in _TableVisualState.values) state: 0,
          };
          for (final view in views) {
            counts[view.visualState] = (counts[view.visualState] ?? 0) + 1;
          }
          final qrCount = views.where((view) => view.table.qrActive).length;

          final query = search.text.trim().toLowerCase();
          final filtered = views.where((view) {
            if (!_matchesTableFilter(view.visualState)) return false;
            if (query.isEmpty) return true;

            final table = view.table;
            final reservation = view.reservation;
            return 'table ${table.number}'.contains(query) ||
                '${table.number}'.contains(query) ||
                '${table.capacity} seats'.contains(query) ||
                (reservation?.customerName.toLowerCase().contains(query) ??
                    false);
          }).toList();

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  context.isCompact ? 14 : 24,
                  18,
                  context.isCompact ? 14 : 24,
                  10,
                ),
                sliver: SliverToBoxAdapter(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _FloorOverview(
                        total: views.length,
                        available: counts[_TableVisualState.available] ?? 0,
                        occupied: counts[_TableVisualState.occupied] ?? 0,
                        reserved: counts[_TableVisualState.reserved] ?? 0,
                        unavailable: counts[_TableVisualState.unavailable] ?? 0,
                        qrActive: qrCount,
                      ),
                      const SizedBox(height: 14),
                      TextField(
                        controller: search,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          prefixIcon: const Icon(Icons.search),
                          hintText: 'Search table number or reservation name',
                          suffixIcon: search.text.isEmpty
                              ? null
                              : IconButton(
                                  tooltip: 'Clear search',
                                  onPressed: () {
                                    search.clear();
                                    setState(() {});
                                  },
                                  icon: const Icon(Icons.close),
                                ),
                        ),
                      ),
                      const SizedBox(height: 10),
                      _TableFilterBar(
                        filter: filter,
                        total: views.length,
                        available: counts[_TableVisualState.available] ?? 0,
                        occupied: counts[_TableVisualState.occupied] ?? 0,
                        reserved: counts[_TableVisualState.reserved] ?? 0,
                        unavailable: counts[_TableVisualState.unavailable] ?? 0,
                        onChanged: (value) => setState(() => filter = value),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              filtered.length == 1
                                  ? '1 table'
                                  : '${filtered.length} tables',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          if (filter != _TableFilter.all || query.isNotEmpty)
                            TextButton.icon(
                              onPressed: () {
                                search.clear();
                                setState(() => filter = _TableFilter.all);
                              },
                              icon: const Icon(Icons.filter_alt_off_outlined),
                              label: const Text('Clear'),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
              if (filtered.isEmpty)
                const SliverFillRemaining(
                  hasScrollBody: false,
                  child: _NoMatchingTables(),
                )
              else
                SliverPadding(
                  padding: EdgeInsets.fromLTRB(
                    context.isCompact ? 14 : 24,
                    0,
                    context.isCompact ? 14 : 24,
                    context.isCompact ? 104 : 32,
                  ),
                  sliver: SliverLayoutBuilder(
                    builder: (context, constraints) {
                      final width = constraints.crossAxisExtent;
                      final columns = width >= 1180
                          ? 4
                          : width >= 820
                          ? 3
                          : width >= 320
                          ? 2
                          : 1;
                      const spacing = 12.0;
                      final cardWidth =
                          (width - ((columns - 1) * spacing)) / columns;

                      return SliverToBoxAdapter(
                        child: Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: [
                            for (final view in filtered)
                              SizedBox(
                                width: cardWidth,
                                child: _TableCard(
                                  data: view,
                                  onLongPress: () => _showTableActions(
                                    context,
                                    ref,
                                    items,
                                    view.table,
                                    staff,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  bool _matchesTableFilter(_TableVisualState state) {
    return switch (filter) {
      _TableFilter.all => true,
      _TableFilter.available => state == _TableVisualState.available,
      _TableFilter.occupied => state == _TableVisualState.occupied,
      _TableFilter.reserved => state == _TableVisualState.reserved,
      _TableFilter.unavailable => state == _TableVisualState.unavailable,
    };
  }

  Reservation? _findReservationForTable(
    RestaurantTable table,
    List<Reservation> reservations,
  ) {
    final matches = reservations
        .where(
          (reservation) =>
              (reservation.status == ReservationStatus.booked ||
                  reservation.status == ReservationStatus.delayed) &&
              (reservation.tableId == table.id ||
                  reservation.tableNumber == table.number),
        )
        .toList()
      ..sort((a, b) => a.effectiveDateTime.compareTo(b.effectiveDateTime));

    if (matches.isEmpty) return null;

    final now = DateTime.now();
    for (final reservation in matches) {
      if (!reservation.effectiveDateTime.isBefore(now)) return reservation;
    }
    return matches.last;
  }

  Future<void> _openTakeawayOrder(
    BuildContext context,
    WidgetRef ref, {
    required List<MenuItem> menu,
    required List<MenuCategory> categories,
    required StaffMember staff,
  }) async {
    final draft = await showStaffOrderBuilder(
      context,
      menu: menu,
      categories: categories,
      askCustomerName: true,
      title: 'New takeaway order',
    );

    if (draft == null || !context.mounted) return;

    try {
      await ref.read(orderRepositoryProvider).createTakeawayOrder(
            staff: staff,
            lines: draft.lines,
            customerName: draft.customerName,
          );

      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Takeaway order created.')),
      );
      context.go('/takeaway');
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _seed(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(tableQrRepositoryProvider).seedStandardTablesIfEmpty();
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _showTableActions(
    BuildContext context,
    WidgetRef ref,
    List<RestaurantTable> tables,
    RestaurantTable table,
    StaffMember? staff,
  ) async {
    final qrActive = table.qrActive;

    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  leading: const Icon(Icons.event_available_outlined),
                  title: Text('Reserve Table ${table.number}'),
                  subtitle: Text('${table.capacity} seats'),
                  onTap: () => Navigator.pop(sheetContext, 'reserve'),
                ),
                ListTile(
                  contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                  enabled: qrActive || (staff != null && table.serviceEnabled),
                  leading: Icon(
                    qrActive ? Icons.qr_code_2 : Icons.qr_code_2_outlined,
                  ),
                  title: Text(
                    qrActive ? 'Close QR ordering' : 'Open QR ordering',
                  ),
                  subtitle: Text(
                    qrActive
                        ? 'Stop customer self-ordering for Table ${table.number}'
                        : !table.serviceEnabled
                        ? 'This table is currently unavailable'
                        : staff == null
                        ? 'Sign in as staff to open QR ordering'
                        : 'Allow customers to scan and order at this table',
                  ),
                  onTap: qrActive || (staff != null && table.serviceEnabled)
                      ? () => Navigator.pop(
                          sheetContext,
                          qrActive ? 'close_qr' : 'open_qr',
                        )
                      : null,
                ),
              ],
            ),
          ),
        );
      },
    );

    if (action == null || !context.mounted) return;

    if (action == 'reserve') {
      await showReservationForTable(
        context,
        ref,
        tables: tables,
        table: table,
      );
      return;
    }

    if (action == 'open_qr') {
      if (staff == null) {
        await showError(context, StateError('Sign in as staff first.'));
        return;
      }

      try {
        await ref
            .read(tableQrRepositoryProvider)
            .startQrSession(table: table, staff: staff);

        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR ordering opened for Table ${table.number}.'),
          ),
        );
      } catch (e) {
        if (context.mounted) await showError(context, e);
      }
      return;
    }

    if (action == 'close_qr') {
      final token = table.activeQrSessionId;
      if (token == null || token.isEmpty) return;

      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          title: const Text('Close QR ordering?'),
          content: Text(
            'Customers using the QR code for Table ${table.number} will no '
            'longer be able to place new orders.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Close QR ordering'),
            ),
          ],
        ),
      );

      if (confirmed != true || !context.mounted) return;

      try {
        await ref
            .read(tableQrRepositoryProvider)
            .closeQrSession(token, reason: 'staff_closed_from_tables');

        if (!context.mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('QR ordering closed for Table ${table.number}.'),
          ),
        );
      } catch (e) {
        if (context.mounted) await showError(context, e);
      }
    }
  }

}

class _TableViewData {
  const _TableViewData({
    required this.table,
    required this.reservation,
    required this.latestOrder,
    required this.visualState,
  });

  final RestaurantTable table;
  final Reservation? reservation;
  final FoodOrder? latestOrder;
  final _TableVisualState visualState;
}

_TableVisualState _visualStateFor({
  required RestaurantTable table,
  required Reservation? reservation,
  required bool hasActiveOrder,
}) {
  if (hasActiveOrder) return _TableVisualState.occupied;
  if (!table.serviceEnabled) return _TableVisualState.unavailable;
  if (reservation != null) return _TableVisualState.reserved;
  return _TableVisualState.available;
}

class _FloorOverview extends StatelessWidget {
  const _FloorOverview({
    required this.total,
    required this.available,
    required this.occupied,
    required this.reserved,
    required this.unavailable,
    required this.qrActive,
  });

  final int total;
  final int available;
  final int occupied;
  final int reserved;
  final int unavailable;
  final int qrActive;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metrics = [
      _FloorMetric(
        icon: Icons.event_seat_outlined,
        value: '$available',
        label: 'Available',
      ),
      _FloorMetric(
        icon: Icons.groups_2_outlined,
        value: '$occupied',
        label: 'Occupied',
      ),
      _FloorMetric(
        icon: Icons.event_outlined,
        value: '$reserved',
        label: 'Reserved',
      ),
      _FloorMetric(
        icon: Icons.qr_code_2,
        value: '$qrActive',
        label: 'QR active',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;
          final title = Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.table_restaurant_outlined,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Floor Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: scheme.onPrimaryContainer,
                          ),
                    ),
                    Text(
                      '$total tables${unavailable > 0 ? ' · $unavailable unavailable' : ''}',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final metric in metrics)
                      SizedBox(
                        width: (constraints.maxWidth - 8) / 2,
                        child: metric,
                      ),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 16),
              for (var i = 0; i < metrics.length; i++) ...[
                Expanded(flex: 2, child: metrics[i]),
                if (i != metrics.length - 1) const SizedBox(width: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _FloorMetric extends StatelessWidget {
  const _FloorMetric({
    required this.icon,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 19, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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

class _TableFilterBar extends StatelessWidget {
  const _TableFilterBar({
    required this.filter,
    required this.total,
    required this.available,
    required this.occupied,
    required this.reserved,
    required this.unavailable,
    required this.onChanged,
  });

  final _TableFilter filter;
  final int total;
  final int available;
  final int occupied;
  final int reserved;
  final int unavailable;
  final ValueChanged<_TableFilter> onChanged;

  @override
  Widget build(BuildContext context) {
    final options = <(_TableFilter, String, int)>[
      (_TableFilter.all, 'All', total),
      (_TableFilter.available, 'Available', available),
      (_TableFilter.occupied, 'Occupied', occupied),
      (_TableFilter.reserved, 'Reserved', reserved),
      (_TableFilter.unavailable, 'Unavailable', unavailable),
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (var i = 0; i < options.length; i++) ...[
            ChoiceChip(
              selected: filter == options[i].$1,
              onSelected: (_) => onChanged(options[i].$1),
              label: Text('${options[i].$2} · ${options[i].$3}'),
            ),
            if (i != options.length - 1) const SizedBox(width: 8),
          ],
        ],
      ),
    );
  }
}

class _NoMatchingTables extends StatelessWidget {
  const _NoMatchingTables();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.search_off_outlined, size: 46, color: scheme.outline),
            const SizedBox(height: 12),
            Text(
              'No tables match',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                  ),
            ),
            const SizedBox(height: 4),
            Text(
              'Try another search or clear the status filter.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _TableCard extends StatelessWidget {
  const _TableCard({required this.data, required this.onLongPress});

  final _TableViewData data;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final table = data.table;
    final state = data.visualState;
    final reservation = data.reservation;
    final latestOrder = data.latestOrder;

    final icon = switch (state) {
      _TableVisualState.available => Icons.event_seat_outlined,
      _TableVisualState.reserved => Icons.event_outlined,
      _TableVisualState.occupied => Icons.groups_2_outlined,
      _TableVisualState.unavailable => Icons.block_outlined,
    };

    final accent = switch (state) {
      _TableVisualState.occupied => scheme.error,
      _TableVisualState.reserved => Colors.amber.shade900,
      _TableVisualState.available => scheme.primary,
      _TableVisualState.unavailable => scheme.outline,
    };

    final background = switch (state) {
      _TableVisualState.occupied => Color.alphaBlend(
          scheme.error.withValues(alpha: 0.07),
          scheme.surface,
        ),
      _TableVisualState.reserved => Color.alphaBlend(
          Colors.amber.withValues(alpha: 0.12),
          scheme.surface,
        ),
      _TableVisualState.available => scheme.surface,
      _TableVisualState.unavailable => scheme.surfaceContainerHighest,
    };

    return Card(
      margin: EdgeInsets.zero,
      color: background,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/tables/${table.id}'),
        onLongPress: onLongPress,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 260;
            final padding = compact ? 12.0 : 16.0;
            final iconSize = compact ? 42.0 : 48.0;

            final identity = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Table ${table.number}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: (compact
                          ? Theme.of(context).textTheme.titleMedium
                          : Theme.of(context).textTheme.titleLarge)
                      ?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.chair_alt_outlined,
                      size: compact ? 14 : 16,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        '${table.capacity} seats',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: (compact
                                ? Theme.of(context).textTheme.bodySmall
                                : Theme.of(context).textTheme.bodyMedium)
                            ?.copyWith(color: scheme.onSurfaceVariant),
                      ),
                    ),
                  ],
                ),
              ],
            );

            return Padding(
              padding: EdgeInsets.all(padding),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                    if (compact) ...[
                      Row(
                        children: [
                          Container(
                            width: iconSize,
                            height: iconSize,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(13),
                            ),
                            child: Icon(icon, color: accent, size: 22),
                          ),
                          const Spacer(),
                          _TableStateChip(state: state, compact: true),
                        ],
                      ),
                      const SizedBox(height: 10),
                      identity,
                    ] else
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: iconSize,
                            height: iconSize,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: accent.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(15),
                            ),
                            child: Icon(icon, color: accent),
                          ),
                          const SizedBox(width: 12),
                          Expanded(child: identity),
                          const SizedBox(width: 8),
                          _TableStateChip(state: state),
                        ],
                      ),
                    // Keep two fixed detail slots on every card so all
                    // table cards have the same height. If a reservation or
                    // active order does not exist, the slot remains empty.
                    const SizedBox(height: 10),
                    SizedBox(
                      height: compact ? 62 : 64,
                      child: reservation == null
                          ? const SizedBox.shrink()
                          : _ReservationInfo(reservation: reservation),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      height: compact ? 62 : 64,
                      child: latestOrder == null
                          ? const SizedBox.shrink()
                          : _LatestOrderInfo(order: latestOrder),
                    ),
                    const SizedBox(height: 10),
                    Divider(height: 1, color: scheme.outlineVariant),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        if (table.qrActive)
                          Container(
                            padding: EdgeInsets.symmetric(
                              horizontal: compact ? 7 : 9,
                              vertical: compact ? 5 : 6,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.tertiaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.qr_code_2,
                                  size: compact ? 14 : 16,
                                  color: scheme.onTertiaryContainer,
                                ),
                                if (!compact) ...[
                                  const SizedBox(width: 5),
                                  Text(
                                    'QR active',
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelMedium
                                        ?.copyWith(
                                          color: scheme.onTertiaryContainer,
                                          fontWeight: FontWeight.w700,
                                        ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        const Spacer(),
                        Text(
                          'Open',
                          style: Theme.of(context).textTheme.labelMedium?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(width: 2),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 17,
                          color: scheme.primary,
                        ),
                      ],
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }
}

enum _TableVisualState { available, reserved, occupied, unavailable }

class _ReservationInfo extends StatelessWidget {
  const _ReservationInfo({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final accent = Colors.amber.shade900;

    final dateText = DateFormat(
      'dd MMM yyyy • h:mm a',
    ).format(reservation.effectiveDateTime);

    final guestText = reservation.guestCount == 1
        ? '1 guest'
        : '${reservation.guestCount} guests';

    final customer = reservation.customerName.trim().isEmpty
        ? 'Reserved customer'
        : reservation.customerName.trim();

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.person_outline, size: 17, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  '$customer • $guestText',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ],
          ),

          const SizedBox(height: 5),

          Row(
            children: [
              Icon(Icons.calendar_month_outlined, size: 17, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  reservation.delayMinutes > 0
                      ? '$dateText · +${reservation.delayMinutes} min'
                      : dateText,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LatestOrderInfo extends StatelessWidget {
  const _LatestOrderInfo({required this.order});

  final FoodOrder order;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final accent = scheme.error;

    final orderNumber = _shortOrderNumber(order.id);

    final created = order.createdAt;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 9),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.72),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accent.withValues(alpha: 0.28)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(Icons.receipt_long_outlined, size: 17, color: accent),
              const SizedBox(width: 7),
              Expanded(
                child: Text(
                  'Latest order • #$orderNumber',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
              ),
            ],
          ),

          const SizedBox(height: 5),

          Row(
            children: [
              Icon(Icons.restaurant_menu_outlined, size: 17, color: accent),
              const SizedBox(width: 7),

              Expanded(
                child: Text(
                  _orderDescription(order, created),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  static String _shortOrderNumber(String id) {
    if (id.length <= 8) {
      return id;
    }

    return id.substring(0, 8);
  }

  static String _orderDescription(FoodOrder order, DateTime? created) {
    final status = switch (order.effectiveStatus()) {
      OrderStatus.reviewing => 'Reviewing',
      OrderStatus.confirmed => 'Preparing',
      OrderStatus.ready => 'Ready',
      OrderStatus.served => 'Served',
      OrderStatus.paid => 'Paid',
      OrderStatus.voided => 'Voided',
    };

    if (created == null) {
      return status;
    }

    final time = DateFormat('h:mm a').format(created);

    return '$status • $time';
  }
}

class _TableStateChip extends StatelessWidget {
  const _TableStateChip({required this.state, this.compact = false});

  final _TableVisualState state;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    late final String label;
    late final Color background;
    late final Color foreground;

    switch (state) {
      case _TableVisualState.occupied:
        label = 'Occupied';
        background = scheme.error.withValues(alpha: 0.14);
        foreground = scheme.error;

      case _TableVisualState.reserved:
        label = 'Reserved';
        background = Colors.amber.withValues(alpha: 0.32);
        foreground = Colors.amber.shade900;

      case _TableVisualState.available:
        label = 'Available';
        background = scheme.primaryContainer.withValues(alpha: 0.55);
        foreground = scheme.onPrimaryContainer;

      case _TableVisualState.unavailable:
        label = 'Unavailable';
        background = scheme.surfaceContainerHighest;
        foreground = scheme.onSurfaceVariant;
    }

    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 8 : 12,
        vertical: compact ? 5 : 6,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: foreground.withValues(alpha: 0.30)),
      ),
      child: Text(
        label,
        style: (compact
                ? Theme.of(context).textTheme.labelSmall
                : Theme.of(context).textTheme.labelMedium)
            ?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
      ),
    );
  }
}

class _EmptyTables extends StatelessWidget {
  const _EmptyTables({required this.onSeed});

  final VoidCallback onSeed;

  @override
  Widget build(BuildContext context) {
    return AdaptivePage(
      maxWidth: 620,
      alignment: Alignment.center,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.table_restaurant_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'No tables configured',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Initialize the demo floor with 12 standard restaurant tables.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onSeed,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Seed 12 tables'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TableError extends StatelessWidget {
  const _TableError({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(message, textAlign: TextAlign.center),
      ),
    );
  }
}
