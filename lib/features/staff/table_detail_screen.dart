import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:foodhub/core/constants/app_constants.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/utils/money.dart';
import '../../data/repositories/billing_service.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'order_builder_dialog.dart';
import 'reservations_screen.dart';
import 'receipt_preview_dialog.dart';
import 'staff_helpers.dart';

String? _customerQrLink(String? token) {
  if (token == null || token.isEmpty) {
    return null;
  }

  final customerRoute = '${AppConstants.customerRoutePrefix}/$token';

  if (kIsWeb) {
    final base = Uri.base;

    if (base.scheme == 'http' || base.scheme == 'https') {
      return base
          .replace(path: '/', query: null, fragment: customerRoute)
          .toString();
    }
  }

  final configuredBaseUrl = AppConstants.customerWebBaseUrl.trim();

  if (configuredBaseUrl.isEmpty) {
    return null;
  }

  final base = Uri.tryParse(configuredBaseUrl);

  if (base == null ||
      (base.scheme != 'http' && base.scheme != 'https') ||
      base.host.isEmpty) {
    return null;
  }

  return base
      .replace(path: '/', query: null, fragment: customerRoute)
      .toString();
}

class TableDetailScreen extends ConsumerWidget {
  const TableDetailScreen({super.key, required this.tableId});

  final String tableId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tableAsync = ref.watch(tableProvider(tableId));
    final ordersAsync = ref.watch(tableOrdersProvider(tableId));
    final takeawayOrdersAsync = ref.watch(takeawayOrdersProvider);
    final staff = ref.watch(staffSessionProvider);
    final menuAsync = ref.watch(availableMenuItemsProvider);
    final categories =
        ref.watch(menuCategoriesProvider).value ?? const <MenuCategory>[];
    final settingsAsync = ref.watch(settingsProvider);
    final reservationsAsync = ref.watch(reservationsProvider);
    final tablesAsync = ref.watch(tablesProvider);
    final customersAsync = ref.watch(customersProvider);

    return tableAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(
          leading: IconButton(
            tooltip: 'Back to tables',
            onPressed: () => context.go('/tables'),
            icon: const Icon(Icons.arrow_back),
          ),
          title: const Text('Table'),
        ),
        body: Center(child: Text('$e')),
      ),
      data: (table) {
        if (table == null) {
          return const Scaffold(body: Center(child: Text('Table not found.')));
        }

        final orders = ordersAsync.value ?? const <FoodOrder>[];

        // Table details are an operational view. Paid and voided orders remain
        // available in Transactions/Reports rather than cluttering this screen.
        final activeOrders =
            orders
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

        final activeTakeawayOrders =
            (takeawayOrdersAsync.value ?? const <FoodOrder>[])
                .where(
                  (order) =>
                      order.originTableId == table.id &&
                      order.status != OrderStatus.paid &&
                      order.status != OrderStatus.voided,
                )
                .toList()
              ..sort(
                (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
                  a.createdAt ?? DateTime(0),
                ),
              );

        final reservation = _findReservationForTable(
          table,
          reservationsAsync.value ?? const <Reservation>[],
        );

        final allTables = tablesAsync.value ?? <RestaurantTable>[table];

        final checkoutOrders = <FoodOrder>[
          ...activeOrders,
          ...activeTakeawayOrders,
        ];

        final hasBlockingOrders = checkoutOrders.any(
          (o) => [
            OrderStatus.reviewing,
            OrderStatus.confirmed,
            OrderStatus.ready,
          ].contains(o.status),
        );

        final hasServedUnpaidOrders = checkoutOrders.any(
          (o) => o.status == OrderStatus.served,
        );

        final canSettle =
            staff != null &&
            settingsAsync.value != null &&
            !hasBlockingOrders &&
            hasServedUnpaidOrders;

        final reservationCard = reservation == null
            ? null
            : _ReservationDetailsCard(
                reservation: reservation,
                tables: allTables,
              );

        final savedOrdersContent =
            ordersAsync.isLoading ||
                takeawayOrdersAsync.isLoading ||
                activeOrders.isNotEmpty ||
                activeTakeawayOrders.isNotEmpty
            ? _CurrentOrderSavedOrders(
                ordersAsync: ordersAsync,
                activeOrders: activeOrders,
                takeawayOrdersAsync: takeawayOrdersAsync,
                activeTakeawayOrders: activeTakeawayOrders,
              )
            : null;

        final savedBillContent =
            activeOrders.isNotEmpty || activeTakeawayOrders.isNotEmpty
            ? _CurrentOrderBillSummary(
                dineInOrders: activeOrders,
                takeawayOrders: activeTakeawayOrders,
              )
            : null;

        final orderComposer =
            menuAsync.value == null || settingsAsync.value == null
            ? Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: menuAsync.isLoading || settingsAsync.isLoading
                      ? const Center(child: CircularProgressIndicator())
                      : Text(
                          menuAsync.hasError
                              ? 'Could not load the menu: ${menuAsync.error}'
                              : 'Restaurant settings are unavailable.',
                        ),
                ),
              )
            : EmbeddedStaffOrderBuilder(
                menu: menuAsync.value!,
                categories: categories,
                settings: settingsAsync.value!,
                customers: customersAsync.value ?? const <CustomerRecord>[],
                initialCustomerName: reservation?.customerName ?? '',
                enabled: staff != null,
                dineInEnabled: table.serviceEnabled,
                savedOrderCount:
                    activeOrders.length + activeTakeawayOrders.length,
                savedOrdersContent: savedOrdersContent,
                savedBillContent: savedBillContent,
                checkoutEnabled: canSettle,
                onCheckout: staff == null
                    ? null
                    : () => _settle(
                        context,
                        ref,
                        table,
                        staff,
                        settingsAsync.value!,
                        activeOrders,
                        activeTakeawayOrders,
                      ),
                onSubmit: (draft) async {
                  final currentStaff = staff;
                  if (currentStaff == null) {
                    throw StateError(
                      'Sign in as staff before creating an order.',
                    );
                  }

                  if (draft.dineInLines.isNotEmpty) {
                    await ref
                        .read(orderRepositoryProvider)
                        .createStaffDineInOrder(
                          table: table,
                          staff: currentStaff,
                          lines: draft.dineInLines,
                          customerName: draft.customerName,
                        );
                  }

                  if (draft.takeawayLines.isNotEmpty) {
                    await ref
                        .read(orderRepositoryProvider)
                        .createTakeawayOrder(
                          staff: currentStaff,
                          lines: draft.takeawayLines,
                          customerName: draft.customerName,
                          originTableId: table.id,
                          originTableNumber: table.number,
                        );
                  }

                  if (!context.mounted) return;

                  final message = draft.isMixed
                      ? 'Dine-in items saved and takeaway order created.'
                      : draft.hasTakeaway
                      ? 'Takeaway order created.'
                      : 'Dine-in order saved.';

                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(SnackBar(content: Text(message)));
                },
              );

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Back to tables',
              onPressed: () => context.go('/tables'),
              icon: const Icon(Icons.arrow_back),
            ),
            title: Text('Table ${table.number}'),
            actions: [
              PopupMenuButton<_TableAction>(
                tooltip: 'Table actions',
                icon: const Icon(Icons.more_vert),
                onSelected: (action) async {
                  switch (action) {
                    case _TableAction.qrOrdering:
                      await _showQrOrdering(
                        context,
                        table: table,
                        staff: staff,
                      );
                      break;
                    case _TableAction.reserve:
                      await showReservationForTable(
                        context,
                        ref,
                        tables: allTables,
                        table: table,
                      );
                      break;
                  }
                },
                itemBuilder: (context) => const [
                  PopupMenuItem(
                    value: _TableAction.qrOrdering,
                    child: ListTile(
                      leading: Icon(Icons.qr_code_2),
                      title: Text('QR ordering'),
                    ),
                  ),
                  PopupMenuItem(
                    value: _TableAction.reserve,
                    child: ListTile(
                      leading: Icon(Icons.event_available_outlined),
                      title: Text('Reserve this table'),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 4),
            ],
          ),
          body: LayoutBuilder(
            builder: (context, constraints) {
              final padding = constraints.maxWidth < 600 ? 12.0 : 20.0;

              return SingleChildScrollView(
                padding: EdgeInsets.fromLTRB(padding, 16, padding, 32),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (reservationCard != null) ...[
                          const SizedBox(height: 14),
                          reservationCard,
                        ],
                        const SizedBox(height: 14),

                        orderComposer,
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Future<void> _showQrOrdering(
    BuildContext context, {
    required RestaurantTable table,
    required StaffMember? staff,
  }) async {
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => Dialog(
        insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720, maxHeight: 760),
          child: SingleChildScrollView(
            child: _QrOrderingSheet(
              tableId: table.id,
              fallbackTable: table,
              staff: staff,
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _settle(
    BuildContext context,
    WidgetRef ref,
    RestaurantTable table,
    StaffMember staff,
    RestaurantSettings settings,
    List<FoodOrder> dineInOrders,
    List<FoodOrder> takeawayOrders,
  ) async {
    var dineInSubtotalCents = 0;
    var takeawaySubtotalCents = 0;

    for (final order in dineInOrders) {
      dineInSubtotalCents += await ref
          .read(orderRepositoryProvider)
          .orderSubtotalCents(order.id);
    }

    for (final order in takeawayOrders) {
      takeawaySubtotalCents += await ref
          .read(orderRepositoryProvider)
          .orderSubtotalCents(order.id);
    }

    if (!context.mounted) return;

    final result = await showDialog<_PaymentDraft>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _PaymentDialog(
        settings: settings,
        dineInSubtotalCents: dineInSubtotalCents,
        takeawaySubtotalCents: takeawaySubtotalCents,
      ),
    );

    if (result == null || !context.mounted) return;

    try {
      final tx = await ref
          .read(cashTransactionRepositoryProvider)
          .settleTable(
            table: table,
            staff: staff,
            settings: settings,
            paymentMethod: result.method,
            discountPercent: result.discount,
            discountReason: result.reason,
            cashReceivedCents: result.cashReceived,
          );

      if (context.mounted) {
        await showReceiptPreview(
          context,
          transaction: tx,
          settingsOverride: settings,
        );
      }
    } catch (e) {
      await showError(context, e);
    }
  }
}

enum _TableAction { qrOrdering, reserve }

Reservation? _findReservationForTable(
  RestaurantTable table,
  List<Reservation> reservations,
) {
  final matches =
      reservations
          .where(
            (reservation) =>
                (reservation.status == ReservationStatus.booked ||
                    reservation.status == ReservationStatus.delayed ||
                    reservation.status == ReservationStatus.seated) &&
                (
                  reservation.tableId != null &&
                  reservation.tableId!.isNotEmpty
                    ? reservation.tableId == table.id
                    : reservation.tableNumber == table.number
                )
          )
          .toList()
        ..sort((a, b) => a.dateTime.compareTo(b.dateTime));

  if (matches.isEmpty) {
    return null;
  }

  final seated = matches
      .where((reservation) => reservation.status == ReservationStatus.seated)
      .toList();

  if (seated.isNotEmpty) {
    return seated.last;
  }

  final now = DateTime.now();

  for (final reservation in matches) {
    if (!reservation.dateTime.isBefore(now)) {
      return reservation;
    }
  }

  return matches.last;
}

String _shortOrderId(String id) => id.length <= 8 ? id : id.substring(0, 8);

class _ReservationDetailsCard extends ConsumerWidget {
  const _ReservationDetailsCard({
    required this.reservation,
    required this.tables,
  });

  final Reservation reservation;
  final List<RestaurantTable> tables;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final dateText = DateFormat(
      'EEE, dd MMM yyyy • h:mm a',
    ).format(reservation.effectiveDateTime);

    final guestText = reservation.guestCount == 1
        ? '1 guest'
        : '${reservation.guestCount} guests';

    final customerName = reservation.customerName.trim().isEmpty
        ? 'Reserved guest'
        : reservation.customerName.trim();

    final accent = reservation.status == ReservationStatus.seated
        ? scheme.primary
        : reservation.status == ReservationStatus.delayed
        ? Colors.orange.shade800
        : Colors.amber.shade900;

    final background = Color.alphaBlend(
      accent.withValues(alpha: 0.09),
      scheme.surface,
    );

    final nextAction =
        reservation.status == ReservationStatus.booked ||
            reservation.status == ReservationStatus.delayed
        ? (
            status: ReservationStatus.seated,
            icon: Icons.chair_alt_outlined,
            label: 'Mark seated',
          )
        : reservation.status == ReservationStatus.seated
        ? (
            status: ReservationStatus.completed,
            icon: Icons.check_circle_outline,
            label: 'Complete',
          )
        : null;

    return Card(
      color: background,
      surfaceTintColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 760;

            final identity = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Reservation',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  customerName,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 4),
                Text(
                  '$guestText • $dateText'
                  '${reservation.delayMinutes > 0 ? ' • +${reservation.delayMinutes} min' : ''}',
                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            );

            final actions = Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                StatusChip(
                  reservationStatusLabel(reservation.status),
                  icon: reservation.status == ReservationStatus.seated
                      ? Icons.chair_alt_outlined
                      : reservation.status == ReservationStatus.delayed
                      ? Icons.schedule_outlined
                      : Icons.bookmark_outline,
                ),
                OutlinedButton.icon(
                  onPressed: () => editExistingReservation(
                    context,
                    ref,
                    tables: tables,
                    reservation: reservation,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                  label: const Text('Edit'),
                ),
                if (reservation.status == ReservationStatus.booked ||
                    reservation.status == ReservationStatus.delayed)
                  OutlinedButton.icon(
                    onPressed: () => updateReservationStatus(
                      context,
                      ref,
                      reservation: reservation,
                      status: ReservationStatus.delayed,
                    ),
                    icon: const Icon(Icons.schedule_outlined, size: 18),
                    label: Text(
                      reservation.status == ReservationStatus.delayed
                          ? 'Change delay'
                          : 'Delay',
                    ),
                  ),
                if (nextAction != null)
                  FilledButton.tonalIcon(
                    onPressed: () => updateReservationStatus(
                      context,
                      ref,
                      reservation: reservation,
                      status: nextAction.status,
                    ),
                    icon: Icon(nextAction.icon, size: 18),
                    label: Text(nextAction.label),
                  ),
                PopupMenuButton<ReservationStatus>(
                  tooltip: 'Change reservation status',
                  onSelected: (status) => updateReservationStatus(
                    context,
                    ref,
                    reservation: reservation,
                    status: status,
                  ),
                  itemBuilder: (context) => [
                    for (final status in ReservationStatus.values)
                      PopupMenuItem(
                        value: status,
                        enabled: status != reservation.status,
                        child: Row(
                          children: [
                            if (status == reservation.status)
                              const Icon(Icons.check, size: 18)
                            else
                              const SizedBox(width: 18),
                            const SizedBox(width: 8),
                            Text(reservationStatusLabel(status)),
                          ],
                        ),
                      ),
                  ],
                  child: Container(
                    width: 42,
                    height: 42,
                    decoration: BoxDecoration(
                      border: Border.all(color: scheme.outlineVariant),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.more_horiz),
                  ),
                ),
              ],
            );

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (compact) ...[
                  identity,
                  const SizedBox(height: 14),
                  actions,
                ] else
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: identity),
                      const SizedBox(width: 18),
                      actions,
                    ],
                  ),
                if (reservation.phone.trim().isNotEmpty ||
                    reservation.notes.trim().isNotEmpty) ...[
                  const SizedBox(height: 14),
                  Divider(color: scheme.outlineVariant),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 22,
                    runSpacing: 10,
                    children: [
                      if (reservation.phone.trim().isNotEmpty)
                        _InlineInfo(
                          icon: Icons.phone_outlined,
                          text: reservation.phone.trim(),
                        ),
                      if (reservation.notes.trim().isNotEmpty)
                        _InlineInfo(
                          icon: Icons.notes_outlined,
                          text: reservation.notes.trim(),
                          flexible: true,
                        ),
                    ],
                  ),
                ],
              ],
            );
          },
        ),
      ),
    );
  }
}

class _InlineInfo extends StatelessWidget {
  const _InlineInfo({
    required this.icon,
    required this.text,
    this.flexible = false,
  });

  final IconData icon;
  final String text;
  final bool flexible;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    final content = Row(
      mainAxisSize: flexible ? MainAxisSize.max : MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: scheme.onSurfaceVariant),
        const SizedBox(width: 8),
        if (flexible)
          Expanded(
            child: Text(text, maxLines: 2, overflow: TextOverflow.ellipsis),
          )
        else
          Text(text),
      ],
    );

    if (!flexible) return content;

    return SizedBox(width: 520, child: content);
  }
}

class _CurrentOrderSavedOrders extends StatelessWidget {
  const _CurrentOrderSavedOrders({
    required this.ordersAsync,
    required this.activeOrders,
    required this.takeawayOrdersAsync,
    required this.activeTakeawayOrders,
  });

  final AsyncValue<List<FoodOrder>> ordersAsync;
  final List<FoodOrder> activeOrders;
  final AsyncValue<List<FoodOrder>> takeawayOrdersAsync;
  final List<FoodOrder> activeTakeawayOrders;

  @override
  Widget build(BuildContext context) {
    final loading = ordersAsync.isLoading || takeawayOrdersAsync.isLoading;
    final hasDineIn = activeOrders.isNotEmpty;
    final hasTakeaway = activeTakeawayOrders.isNotEmpty;

    if (loading && !hasDineIn && !hasTakeaway) {
      return const LinearProgressIndicator();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (loading) ...[
          const LinearProgressIndicator(),
          const SizedBox(height: 8),
        ],
        if (hasDineIn) ...[
          Text(
            'Dine-in',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < activeOrders.length; i++) ...[
            _CurrentOrderSavedOrder(order: activeOrders[i]),
            if (i != activeOrders.length - 1) const SizedBox(height: 8),
          ],
        ],
        if (hasDineIn && hasTakeaway) const SizedBox(height: 12),
        if (hasTakeaway) ...[
          Text(
            'Takeaway from this table',
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < activeTakeawayOrders.length; i++) ...[
            _CurrentOrderSavedOrder(order: activeTakeawayOrders[i]),
            if (i != activeTakeawayOrders.length - 1) const SizedBox(height: 8),
          ],
        ],
      ],
    );
  }
}

class _CurrentOrderSavedOrder extends ConsumerWidget {
  const _CurrentOrderSavedOrder({required this.order});

  final FoodOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final itemsAsync = ref.watch(orderItemsProvider(order.id));
    final effective = order.effectiveStatus();
    final isTakeaway = order.source == OrderSource.takeaway;
    final displayNumber = isTakeaway && order.takeawayNumber != null
        ? order.takeawayNumber!.toString().padLeft(5, '0')
        : _shortOrderId(order.id);

    final orderedBy = order.source == OrderSource.customer
        ? 'Customer'
        : 'Staff · ${order.staffName?.trim().isNotEmpty == true ? order.staffName!.trim() : 'Unknown'}';
    final customerName = order.customerName?.trim() ?? '';
    final orderIdentity = customerName.isEmpty
        ? orderedBy
        : '$orderedBy · Customer: $customerName';

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  isTakeaway
                      ? 'Takeaway #$displayNumber'
                      : 'Order #$displayNumber',
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
              StatusChip(prettyEnum(effective)),
            ],
          ),
          const SizedBox(height: 3),
          Text(
            orderIdentity,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 6),
          itemsAsync.when(
            loading: () => const LinearProgressIndicator(),
            error: (e, _) => Text('$e'),
            data: (items) => OrderItemsView(items: items, compact: true),
          ),
        ],
      ),
    );
  }
}

class _CurrentOrderBillSummary extends ConsumerWidget {
  const _CurrentOrderBillSummary({
    required this.dineInOrders,
    required this.takeawayOrders,
  });

  final List<FoodOrder> dineInOrders;
  final List<FoodOrder> takeawayOrders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return FutureBuilder<({int dineIn, int takeaway})>(
      future: _subtotals(ref),
      builder: (context, snapshot) {
        final subtotals = snapshot.data ?? (dineIn: 0, takeaway: 0);
        final settings =
            ref.watch(settingsProvider).value ?? const RestaurantSettings();
        final billingService = ref.read(billingServiceProvider);

        final dineInEstimate = billingService.calculate(
          subtotalCents: subtotals.dineIn,
          settings: settings,
          takeaway: false,
        );

        final takeawayEstimate = billingService.calculate(
          subtotalCents: subtotals.takeaway,
          settings: settings,
          takeaway: true,
        );

        final combinedTotal =
            dineInEstimate.grandTotalCents + takeawayEstimate.grandTotalCents;

        Widget row(String label, int cents, {bool total = false}) {
          return Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    label,
                    style: total
                        ? const TextStyle(fontWeight: FontWeight.w800)
                        : null,
                  ),
                ),
                Text(
                  formatMoney(cents),
                  style: total
                      ? Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                        )
                      : null,
                ),
              ],
            ),
          );
        }

        Widget section({
          required BillingSnapshot estimate,
          required bool takeaway,
        }) {
          final showServiceCharge =
              !takeaway &&
              (estimate.serviceChargeCents != 0 ||
                  (settings.serviceChargeEnabled &&
                      settings.serviceChargeDineIn));
          final showServiceTax =
              settings.serviceTaxEnabled || estimate.serviceTaxCents != 0;
          final showTakeawayCharge =
              takeaway &&
              (settings.takeawayChargeEnabled ||
                  estimate.takeawayChargeCents != 0);

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showServiceCharge)
                row('Service charge', estimate.serviceChargeCents),
              if (showServiceTax) row('Service tax', estimate.serviceTaxCents),
              if (showTakeawayCharge)
                row('Takeaway fee', estimate.takeawayChargeCents),
            ],
          );
        }

        final dineInHasCharges =
            dineInOrders.isNotEmpty &&
            (dineInEstimate.serviceChargeCents != 0 ||
                (settings.serviceChargeEnabled &&
                    settings.serviceChargeDineIn) ||
                settings.serviceTaxEnabled ||
                dineInEstimate.serviceTaxCents != 0);

        final takeawayHasCharges =
            takeawayOrders.isNotEmpty &&
            (settings.serviceTaxEnabled ||
                takeawayEstimate.serviceTaxCents != 0 ||
                settings.takeawayChargeEnabled ||
                takeawayEstimate.takeawayChargeCents != 0);

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (dineInHasCharges)
              section(estimate: dineInEstimate, takeaway: false),
            if (takeawayHasCharges)
              section(estimate: takeawayEstimate, takeaway: true),
            if (dineInHasCharges || takeawayHasCharges)
              const SizedBox(height: 22),
            row('Total', combinedTotal, total: true),
            if (snapshot.connectionState == ConnectionState.waiting) ...[
              const SizedBox(height: 8),
              const LinearProgressIndicator(),
            ],
          ],
        );
      },
    );
  }

  Future<({int dineIn, int takeaway})> _subtotals(WidgetRef ref) async {
    var dineIn = 0;
    var takeaway = 0;

    for (final order in dineInOrders) {
      dineIn += await ref
          .read(orderRepositoryProvider)
          .orderSubtotalCents(order.id);
    }

    for (final order in takeawayOrders) {
      takeaway += await ref
          .read(orderRepositoryProvider)
          .orderSubtotalCents(order.id);
    }

    return (dineIn: dineIn, takeaway: takeaway);
  }
}

class _QrOrderingSheet extends ConsumerWidget {
  const _QrOrderingSheet({
    required this.tableId,
    required this.fallbackTable,
    required this.staff,
  });

  final String tableId;
  final RestaurantTable fallbackTable;
  final StaffMember? staff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final liveTable = ref.watch(tableProvider(tableId)).value ?? fallbackTable;
    return _QrSessionCard(table: liveTable, staff: staff);
  }
}

class _QrSessionCard extends ConsumerWidget {
  const _QrSessionCard({required this.table, required this.staff});

  final RestaurantTable table;
  final StaffMember? staff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    final token = table.activeQrSessionId;
    final link = _customerQrLink(token);
    final hasActiveSession = token != null;

    return Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.qr_code_2,
                  color: scheme.onPrimaryContainer,
                  size: 26,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'QR ordering · Table ${table.number}',
                      style: Theme.of(context).textTheme.headlineSmall
                          ?.copyWith(fontWeight: FontWeight.w800),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      hasActiveSession
                          ? 'Customers can scan and order directly from this table.'
                          : 'Start a session when this table is ready for customer self-ordering.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              _QrStatusPill(active: hasActiveSession),
              const SizedBox(width: 4),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Divider(color: scheme.outlineVariant, height: 1),
          const SizedBox(height: 20),
          if (!hasActiveSession)
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: scheme.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline, color: scheme.primary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'No active QR session. Staff ordering can still be used normally.',
                          style: Theme.of(context).textTheme.bodyMedium,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: staff == null || !table.serviceEnabled
                          ? null
                          : () async {
                              try {
                                await ref
                                    .read(tableQrRepositoryProvider)
                                    .startQrSession(
                                      table: table,
                                      staff: staff!,
                                    );

                                if (!context.mounted) return;

                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'QR ordering session started.',
                                    ),
                                  ),
                                );
                              } catch (e) {
                                if (context.mounted) {
                                  await showError(context, e);
                                }
                              }
                            },
                      icon: const Icon(Icons.play_arrow_rounded),
                      label: const Text('Start QR ordering'),
                    ),
                  ),
                ],
              ),
            )
          else if (link != null)
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 590;

                final qrPanel = Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(18),
                    border: Border.all(color: scheme.outlineVariant),
                    boxShadow: [
                      BoxShadow(
                        color: scheme.shadow.withValues(alpha: 0.08),
                        blurRadius: 18,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: QrImageView(data: link, size: compact ? 210 : 220),
                );

                final details = Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Ready for customers',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Ask customers to scan the code with their phone camera. '
                      'They will open the menu for Table ${table.number} and can order immediately.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurfaceVariant,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 16),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.link_outlined,
                            size: 18,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: SelectableText(
                              link,
                              maxLines: 2,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: scheme.onSurfaceVariant),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      spacing: 10,
                      runSpacing: 10,
                      children: [
                        FilledButton.icon(
                          onPressed: () async {
                            await Clipboard.setData(ClipboardData(text: link));
                            if (!context.mounted) return;
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text('Customer ordering link copied.'),
                              ),
                            );
                          },
                          icon: const Icon(Icons.copy_outlined),
                          label: const Text('Copy ordering link'),
                        ),
                        _CloseQrSessionButton(token: token),
                      ],
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.info_outline,
                          size: 17,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            'Closing this session immediately stops new customer orders from this QR code.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                      ],
                    ),
                  ],
                );

                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Center(child: qrPanel),
                      const SizedBox(height: 20),
                      details,
                    ],
                  );
                }

                return Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    qrPanel,
                    const SizedBox(width: 24),
                    Expanded(child: details),
                  ],
                );
              },
            )
          else
            _QrConfigurationRequired(token: token),
        ],
      ),
    );
  }
}

class _QrStatusPill extends StatelessWidget {
  const _QrStatusPill({required this.active});

  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final background = active
        ? scheme.primaryContainer
        : scheme.surfaceContainerHighest;
    final foreground = active
        ? scheme.onPrimaryContainer
        : scheme.onSurfaceVariant;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            active ? Icons.check_circle_outline : Icons.pause_circle_outline,
            size: 16,
            color: foreground,
          ),
          const SizedBox(width: 5),
          Text(
            active ? 'Active' : 'Inactive',
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }
}

class _PaymentDraft {
  const _PaymentDraft({
    required this.method,
    required this.discount,
    this.reason,
    this.cashReceived,
  });
  final PaymentMethod method;
  final int discount;
  final String? reason;
  final int? cashReceived;
}

class _PaymentDialog extends StatefulWidget {
  const _PaymentDialog({
    required this.settings,
    required this.dineInSubtotalCents,
    required this.takeawaySubtotalCents,
  });

  final RestaurantSettings settings;
  final int dineInSubtotalCents;
  final int takeawaySubtotalCents;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  PaymentMethod method = PaymentMethod.card;
  int discount = 0;
  final reason = TextEditingController();
  final cash = TextEditingController();

  BillingSnapshot _billing({
    required int subtotalCents,
    required bool takeaway,
    required int discountPercent,
  }) {
    // Avoid adding a takeaway fee when there is no takeaway subtotal in this
    // checkout. This mirrors the settlement repository, which only calculates
    // a takeaway bill when takeaway orders actually exist.
    if (subtotalCents <= 0) {
      return BillingSnapshot(
        subtotalCents: 0,
        discountPercent: discountPercent,
        discountCents: 0,
        serviceChargeCents: 0,
        serviceTaxCents: 0,
        takeawayChargeCents: 0,
        roundingCents: 0,
        grandTotalCents: 0,
      );
    }

    return const BillingService().calculate(
      subtotalCents: subtotalCents,
      settings: widget.settings,
      takeaway: takeaway,
      discountPercent: discountPercent,
      discountReason: 'Payment preview',
    );
  }

  BillingSnapshot get _originalDineIn => _billing(
    subtotalCents: widget.dineInSubtotalCents,
    takeaway: false,
    discountPercent: 0,
  );

  BillingSnapshot get _originalTakeaway => _billing(
    subtotalCents: widget.takeawaySubtotalCents,
    takeaway: true,
    discountPercent: 0,
  );

  BillingSnapshot get _discountedDineIn => _billing(
    subtotalCents: widget.dineInSubtotalCents,
    takeaway: false,
    discountPercent: discount,
  );

  BillingSnapshot get _discountedTakeaway => _billing(
    subtotalCents: widget.takeawaySubtotalCents,
    takeaway: true,
    discountPercent: discount,
  );

  int get _originalTotalCents =>
      _originalDineIn.grandTotalCents + _originalTakeaway.grandTotalCents;

  int get _finalTotalCents =>
      _discountedDineIn.grandTotalCents + _discountedTakeaway.grandTotalCents;

  int get _foodDiscountCents =>
      _discountedDineIn.discountCents + _discountedTakeaway.discountCents;

  int? get _cashReceivedCents {
    final value = double.tryParse(cash.text.trim());
    if (value == null || value < 0) return null;
    return (value * 100).round();
  }

  bool get _requiresDiscountReason =>
      discount > 0 &&
      discount >= widget.settings.discountReasonThresholdPercent;

  bool get _cashIsValid {
    if (method != PaymentMethod.cash || _finalTotalCents <= 0) return true;
    final received = _cashReceivedCents;
    return received != null && received >= _finalTotalCents;
  }

  List<int> _quickCashAmounts(int dueCents) {
    if (dueCents <= 0) return const <int>[];

    int ceilTo(int increment) {
      return ((dueCents + increment - 1) ~/ increment) * increment;
    }

    final candidates = <int>{
      dueCents,
      ceilTo(100),
      ceilTo(500),
      ceilTo(1000),
      ceilTo(5000),
    }.toList()..sort();

    return candidates.take(4).toList();
  }

  void _setCashAmount(int cents) {
    cash.text = (cents / 100).toStringAsFixed(2);
    setState(() {});
  }

  @override
  void dispose() {
    reason.dispose();
    cash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final originalTotal = _originalTotalCents;
    final finalTotal = _finalTotalCents;
    final cashReceived = _cashReceivedCents;
    final changeCents = cashReceived == null ? null : cashReceived - finalTotal;
    final quickAmounts = _quickCashAmounts(finalTotal);

    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(22),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(
                      Icons.point_of_sale_outlined,
                      color: scheme.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Checkout',
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          'Review the final amount and collect payment.',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close',
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const SizedBox(height: 18),

              // Total / discount summary.
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _PaymentAmountRow(
                      label: 'Original total',
                      cents: originalTotal,
                    ),
                    if (discount > 0) ...[
                      const SizedBox(height: 6),
                      _PaymentAmountRow(
                        label: 'Food discount ($discount%)',
                        cents: -_foodDiscountCents,
                        valueColor: scheme.primary,
                      ),
                    ],
                    const Divider(height: 22),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Expanded(
                          child: Text(
                            'Price after discount',
                            style: TextStyle(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          formatMoney(finalTotal),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w900),
                        ),
                      ],
                    ),
                    if (discount > 0 && originalTotal > finalTotal) ...[
                      const SizedBox(height: 4),
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Total savings ${formatMoney(originalTotal - finalTotal)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 18),

              Text(
                'Discount',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final value in const [0, 10, 50, 100])
                    ChoiceChip(
                      label: Text(value == 0 ? 'No discount' : '$value%'),
                      selected: discount == value,
                      onSelected: (_) {
                        setState(() {
                          discount = value;
                          if (!_requiresDiscountReason) {
                            reason.clear();
                          }
                          if (method == PaymentMethod.cash) {
                            cash.clear();
                          }
                        });
                      },
                    ),
                ],
              ),
              if (_requiresDiscountReason) ...[
                const SizedBox(height: 12),
                TextField(
                  controller: reason,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.edit_note_outlined),
                    labelText: 'Discount reason',
                    hintText: 'Required for this discount',
                  ),
                ),
              ],
              const SizedBox(height: 20),

              Text(
                'Payment method',
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 8),
              SegmentedButton<PaymentMethod>(
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(
                    value: PaymentMethod.cash,
                    icon: Icon(Icons.payments_outlined),
                    label: Text('Cash'),
                  ),
                  ButtonSegment(
                    value: PaymentMethod.card,
                    icon: Icon(Icons.credit_card_outlined),
                    label: Text('Card'),
                  ),
                ],
                selected: {method},
                onSelectionChanged: (selection) {
                  setState(() {
                    method = selection.first;
                    if (method != PaymentMethod.cash) {
                      cash.clear();
                    }
                  });
                },
              ),

              if (method == PaymentMethod.cash && finalTotal > 0) ...[
                const SizedBox(height: 18),
                Text(
                  'Cash received',
                  style: Theme.of(
                    context,
                  ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 6),
                Text(
                  'Choose the exact amount or a nearby rounded amount.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (var index = 0; index < quickAmounts.length; index++)
                      ActionChip(
                        avatar: Icon(
                          index == 0
                              ? Icons.check_circle_outline
                              : Icons.payments_outlined,
                          size: 17,
                        ),
                        label: Text(
                          index == 0
                              ? 'Exact ${formatMoney(quickAmounts[index])}'
                              : formatMoney(quickAmounts[index]),
                        ),
                        onPressed: () => _setCashAmount(quickAmounts[index]),
                      ),
                  ],
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: cash,
                  onChanged: (_) => setState(() {}),
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    prefixText: 'RM ',
                    labelText: 'Other cash amount',
                    hintText: '0.00',
                  ),
                ),
                const SizedBox(height: 10),
                AnimatedSwitcher(
                  duration: const Duration(milliseconds: 160),
                  child: cashReceived == null
                      ? Container(
                          key: const ValueKey('cash-helper'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: const Text(
                            'Select a quick amount or enter the cash received.',
                          ),
                        )
                      : changeCents! < 0
                      ? Container(
                          key: const ValueKey('cash-short'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.errorContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                color: scheme.onErrorContainer,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Still short ${formatMoney(-changeCents)}',
                                  style: TextStyle(
                                    color: scheme.onErrorContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        )
                      : Container(
                          key: const ValueKey('cash-change'),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Row(
                            children: [
                              Icon(
                                changeCents == 0
                                    ? Icons.check_circle_outline
                                    : Icons.currency_exchange_outlined,
                                color: scheme.onPrimaryContainer,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  changeCents == 0
                                      ? 'Exact amount — no change required.'
                                      : 'Change to customer: ${formatMoney(changeCents)}',
                                  style: TextStyle(
                                    color: scheme.onPrimaryContainer,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              ],

              if (finalTotal == 0) ...[
                const SizedBox(height: 16),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Nothing to collect after discount.',
                    style: TextStyle(
                      color: scheme.onPrimaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],

              const SizedBox(height: 22),
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 2,
                    child: FilledButton.icon(
                      onPressed: !_cashIsValid
                          ? null
                          : () {
                              if (_requiresDiscountReason &&
                                  reason.text.trim().isEmpty) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text(
                                      'Enter a reason for this discount.',
                                    ),
                                  ),
                                );
                                return;
                              }

                              Navigator.pop(
                                context,
                                _PaymentDraft(
                                  method: method,
                                  discount: discount,
                                  reason: reason.text.trim().isEmpty
                                      ? null
                                      : reason.text.trim(),
                                  cashReceived: method == PaymentMethod.cash
                                      ? _cashReceivedCents
                                      : null,
                                ),
                              );
                            },
                      icon: Icon(
                        method == PaymentMethod.cash
                            ? Icons.payments_outlined
                            : Icons.credit_card_outlined,
                      ),
                      label: Text(
                        finalTotal == 0
                            ? 'Complete'
                            : method == PaymentMethod.cash
                            ? 'Pay ${formatMoney(finalTotal)}'
                            : 'Charge ${formatMoney(finalTotal)}',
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

class _PaymentAmountRow extends StatelessWidget {
  const _PaymentAmountRow({
    required this.label,
    required this.cents,
    this.valueColor,
  });

  final String label;
  final int cents;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          cents < 0 ? '-${formatMoney(-cents)}' : formatMoney(cents),
          style: TextStyle(color: valueColor, fontWeight: FontWeight.w700),
        ),
      ],
    );
  }
}

class _QrConfigurationRequired extends ConsumerWidget {
  const _QrConfigurationRequired({required this.token});

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),

              const SizedBox(width: 12),

              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customer web address is not configured',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        color: scheme.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),

                    const SizedBox(height: 6),

                    Text(
                      'Android cannot use Uri.base as a customer web '
                      'address. Start FoodHub with '
                      'CUSTOMER_WEB_BASE_URL pointing to the deployed '
                      'customer web app.',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                        color: scheme.onErrorContainer,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          SelectableText(
            '--dart-define='
            'CUSTOMER_WEB_BASE_URL=https://your-domain.com',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: scheme.onErrorContainer,
              fontFamily: 'monospace',
            ),
          ),

          const SizedBox(height: 16),

          _CloseQrSessionButton(token: token),
        ],
      ),
    );
  }
}

class _CloseQrSessionButton extends ConsumerWidget {
  const _CloseQrSessionButton({required this.token});

  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    return OutlinedButton.icon(
      style: OutlinedButton.styleFrom(
        foregroundColor: scheme.error,
        side: BorderSide(color: scheme.error.withValues(alpha: 0.45)),
      ),
      onPressed: () async {
        final confirmed = await showDialog<bool>(
          context: context,
          builder: (dialogContext) => AlertDialog(
            title: const Text('Close QR session?'),
            content: const Text(
              'Customers will no longer be able to submit new orders using this QR code.',
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext, false),
                child: const Text('Keep active'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: scheme.error,
                  foregroundColor: scheme.onError,
                ),
                onPressed: () => Navigator.pop(dialogContext, true),
                child: const Text('Close session'),
              ),
            ],
          ),
        );

        if (confirmed != true || !context.mounted) return;

        try {
          await ref
              .read(tableQrRepositoryProvider)
              .closeQrSession(token, reason: 'staff_closed');

          if (!context.mounted) return;

          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('QR ordering session closed.')),
          );
        } catch (e) {
          if (context.mounted) {
            await showError(context, e);
          }
        }
      },
      icon: const Icon(Icons.power_settings_new_rounded),
      label: const Text('End session'),
    );
  }
}
