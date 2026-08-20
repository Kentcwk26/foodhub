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

class TablesScreen extends ConsumerWidget {
  const TablesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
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

          return CustomScrollView(
            slivers: [
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  context.isCompact ? 16 : 24,
                  20,
                  context.isCompact ? 16 : 24,
                  context.isCompact ? 24 : 32,
                ),
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.crossAxisExtent;

                    final columns = width >= 1120
                        ? 4
                        : width >= 760
                        ? 3
                        : width >= 500
                        ? 2
                        : 1;

                    return SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,

                        // Slightly taller so the
                        // reservation/order information
                        // has enough room.
                        childAspectRatio: columns == 1 ? 2.05 : 1.42,
                      ),
                      delegate: SliverChildBuilderDelegate((context, index) {
                        final table = items[index];

                        final reservation = _findReservationForTable(
                          table,
                          reservationItems,
                        );

                        return _TableCard(
                          table,
                          reservation: reservation,
                          onLongPress: () =>
                              _showTableActions(context, ref, items, table),
                        );
                      }, childCount: items.length),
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

  Reservation? _findReservationForTable(
    RestaurantTable table,
    List<Reservation> reservations,
  ) {
    final matches =
        reservations
            .where(
              (reservation) =>
                  (reservation.status == ReservationStatus.booked ||
                      reservation.status == ReservationStatus.delayed) &&
                  (reservation.tableId == table.id ||
                      reservation.tableNumber == table.number),
            )
            .toList()
          ..sort((a, b) => a.effectiveDateTime.compareTo(b.effectiveDateTime));

    if (matches.isEmpty) {
      return null;
    }

    final now = DateTime.now();

    // Prefer the next upcoming reservation.
    for (final reservation in matches) {
      if (!reservation.effectiveDateTime.isBefore(now)) {
        return reservation;
      }
    }

    // If an old reservation is still marked
    // booked, show the most recent one so staff
    // can notice it needs updating.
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

    if (draft == null || !context.mounted) {
      return;
    }

    try {
      await ref
          .read(orderRepositoryProvider)
          .createTakeawayOrder(
            staff: staff,
            lines: draft.lines,
            customerName: draft.customerName,
          );

      if (!context.mounted) {
        return;
      }

      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Takeaway order created.')));

      context.go('/takeaway');
    } catch (e) {
      if (context.mounted) {
        await showError(context, e);
      }
    }
  }

  Future<void> _seed(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(tableQrRepositoryProvider).seedStandardTablesIfEmpty();
    } catch (e) {
      if (context.mounted) {
        await showError(context, e);
      }
    }
  }

  Future<void> _showTableActions(
    BuildContext context,
    WidgetRef ref,
    List<RestaurantTable> tables,
    RestaurantTable table,
  ) async {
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
              ],
            ),
          ),
        );
      },
    );

    if (action != 'reserve' || !context.mounted) {
      return;
    }

    await showReservationForTable(context, ref, tables: tables, table: table);
  }
}

class _TableCard extends ConsumerWidget {
  const _TableCard(
    this.table, {
    required this.reservation,
    required this.onLongPress,
  });

  final RestaurantTable table;
  final Reservation? reservation;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    final ordersAsync = ref.watch(tableOrdersProvider(table.id));

    final allOrders = ordersAsync.value ?? const <FoodOrder>[];

    // Paid and voided orders are historical.
    //
    // An occupied table MUST have at least one
    // operational/unpaid order.
    final activeOrders =
        allOrders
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

    final hasActiveOrder = latestOrder != null;

    // IMPORTANT:
    //
    // Do not trust table.status alone for the
    // visual occupied state. Older QR-session
    // logic marked the table occupied before
    // an order existed.
    //
    // Active order => occupied.
    final isOccupied = hasActiveOrder;

    // If there is no active order and there is
    // an upcoming booked reservation, the table
    // is RESERVED instead.
    final isReserved = !isOccupied && reservation != null;

    final visualState = !table.serviceEnabled && !isOccupied
        ? _TableVisualState.unavailable
        : isOccupied
        ? _TableVisualState.occupied
        : isReserved
        ? _TableVisualState.reserved
        : _TableVisualState.available;

    final icon = switch (visualState) {
      _TableVisualState.available => Icons.event_seat_outlined,
      _TableVisualState.reserved => Icons.event_outlined,
      _TableVisualState.occupied => Icons.groups_2_outlined,
      _TableVisualState.unavailable => Icons.block_outlined,
    };

    final cardColor = switch (visualState) {
      _TableVisualState.occupied => Color.alphaBlend(
        Colors.red.withValues(alpha: 0.18),
        scheme.surface,
      ),

      _TableVisualState.reserved => Color.alphaBlend(
        Colors.amber.withValues(alpha: 0.28),
        scheme.surface,
      ),

      _TableVisualState.available => scheme.surface,
      _TableVisualState.unavailable => scheme.surfaceContainerHighest,
    };

    final accentColor = switch (visualState) {
      _TableVisualState.occupied => scheme.error,
      _TableVisualState.reserved => Colors.amber.shade900,
      _TableVisualState.available => scheme.primary,
      _TableVisualState.unavailable => scheme.outline,
    };

    final iconBackground = Color.alphaBlend(
      accentColor.withValues(alpha: 0.15),
      cardColor,
    );

    return Card(
      color: cardColor,
      surfaceTintColor: Colors.transparent,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/tables/${table.id}'),
        onLongPress: onLongPress,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: iconBackground,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: accentColor),
                  ),

                  const SizedBox(width: 12),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Table ${table.number}',
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${table.capacity} seats',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),

                  const Icon(Icons.chevron_right),
                ],
              ),

              // Reserved table information.
              if (isReserved && reservation != null) ...[
                const SizedBox(height: 12),
                _ReservationInfo(reservation: reservation!),
              ],

              if (isOccupied) ...[
                const SizedBox(height: 12),
                _LatestOrderInfo(order: latestOrder),
              ],

              const Spacer(),

              Row(
                children: [
                  _TableStateChip(state: visualState),

                  const Spacer(),

                  // A QR session may be active before
                  // the customer actually orders.
                  // QR active therefore does not mean
                  // occupied anymore.
                  if (table.qrActive)
                    Tooltip(
                      message: 'QR ordering active',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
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
                              size: 17,
                              color: scheme.onTertiaryContainer,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'QR',
                              style: TextStyle(
                                color: scheme.onTertiaryContainer,
                              ),
                            ),
                          ],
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
  const _TableStateChip({required this.state});

  final _TableVisualState state;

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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: foreground.withValues(alpha: 0.30)),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelMedium?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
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
