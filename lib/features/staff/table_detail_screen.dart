import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:foodhub/core/constants/app_constants.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'order_builder_dialog.dart';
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
    final staff = ref.watch(staffSessionProvider);
    final menuAsync = ref.watch(availableMenuItemsProvider);
    final categories =
        ref.watch(menuCategoriesProvider).value ?? const <MenuCategory>[];
    final settingsAsync = ref.watch(settingsProvider);
    final reservationsAsync = ref.watch(reservationsProvider);

    return tableAsync.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => Scaffold(
        appBar: AppBar(title: const Text('Table')),
        body: Center(child: Text('$e')),
      ),
      data: (table) {
        if (table == null)
          return const Scaffold(body: Center(child: Text('Table not found.')));
        final orders = ordersAsync.value ?? const <FoodOrder>[];
        // Table details are an operational view. Historical paid/voided orders
        // stay available in Transactions/Reports instead of cluttering the table.
        final activeOrders = orders
            .where(
              (order) =>
                  order.status != OrderStatus.paid &&
                  order.status != OrderStatus.voided,
            )
            .toList();

        final reservation = _findReservationForTable(
          table,
          reservationsAsync.value ?? const <Reservation>[],
        );

        final displayStatus = activeOrders.isNotEmpty
            ? (table.status == TableStatus.paymentPending
                  ? 'Payment pending'
                  : 'Occupied')
            : reservation != null
            ? 'Reserved'
            : 'Available';

        final displayStatusIcon = activeOrders.isNotEmpty
            ? Icons.groups_2_outlined
            : reservation != null
            ? Icons.event_outlined
            : Icons.event_seat_outlined;

        final hasBlockingOrders = activeOrders.any(
          (o) => [
            OrderStatus.reviewing,
            OrderStatus.confirmed,
            OrderStatus.ready,
          ].contains(o.status),
        );
        final hasServedUnpaidOrders = activeOrders.any(
          (o) => o.status == OrderStatus.served,
        );
        final canSettle =
            staff != null &&
            settingsAsync.value != null &&
            !hasBlockingOrders &&
            hasServedUnpaidOrders;

        return Scaffold(
          appBar: AppBar(
            leading: IconButton(
              tooltip: 'Back to tables',
              onPressed: () => context.go('/tables'),
              icon: const Icon(Icons.arrow_back),
            ),
            title: Text('Table ${table.number}'),
          ),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  StatusChip(displayStatus, icon: displayStatusIcon),
                  StatusChip(
                    '${table.capacity} seats',
                    icon: Icons.chair_outlined,
                  ),
                  StatusChip(
                    table.qrActive ? 'QR active' : 'QR inactive',
                    icon: Icons.qr_code_2,
                  ),
                ],
              ),
              if (reservation != null) ...[
                const SizedBox(height: 16),
                _ReservationDetailsCard(reservation: reservation),
              ],
              const SizedBox(height: 16),
              _QrSessionCard(table: table, staff: staff),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Orders',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                  ),
                  FilledButton.icon(
                    onPressed: staff == null || menuAsync.value == null
                        ? null
                        : () async {
                            final draft = await showStaffOrderBuilder(
                              context,
                              menu: menuAsync.value!,
                              categories: categories,
                              title:
                                  'Add dine-in order · Table ${table.number}',
                            );
                            if (draft == null || !context.mounted) return;
                            try {
                              await ref
                                  .read(orderRepositoryProvider)
                                  .createStaffDineInOrder(
                                    table: table,
                                    staff: staff,
                                    lines: draft.lines,
                                  );
                              if (context.mounted)
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Order sent to Kitchen.'),
                                  ),
                                );
                            } catch (e) {
                              await showError(context, e);
                            }
                          },
                    icon: const Icon(Icons.add),
                    label: const Text('Add order'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (ordersAsync.isLoading) const LinearProgressIndicator(),
              if (!ordersAsync.isLoading && activeOrders.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(20),
                    child: Text('No active orders for this table.'),
                  ),
                ),
              for (final order in activeOrders) _OrderCard(order: order),
              const SizedBox(height: 16),
              _BillPreview(table: table, orders: activeOrders),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  if (!canSettle)
                    Flexible(
                      child: Padding(
                        padding: const EdgeInsets.only(right: 12),
                        child: Text(
                          hasBlockingOrders
                              ? 'Serve all active orders before settlement.'
                              : 'A served unpaid order is required before settlement.',
                          textAlign: TextAlign.right,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ),
                  FilledButton.icon(
                    onPressed: !canSettle
                        ? null
                        : () => _settle(
                            context,
                            ref,
                            table,
                            staff,
                            settingsAsync.value!,
                          ),
                    icon: const Icon(Icons.point_of_sale),
                    label: const Text('Settle Table'),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _settle(
    BuildContext context,
    WidgetRef ref,
    RestaurantTable table,
    StaffMember staff,
    RestaurantSettings settings,
  ) async {
    final result = await showDialog<_PaymentDraft>(
      context: context,
      builder: (_) => _PaymentDialog(settings: settings),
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Paid ${formatMoney(tx.billing.grandTotalCents)} · Transaction ${tx.id}',
            ),
          ),
        );
      }
    } catch (e) {
      await showError(context, e);
    }
  }
}

Reservation? _findReservationForTable(
  RestaurantTable table,
  List<Reservation> reservations,
) {
  final matches =
      reservations
          .where(
            (reservation) =>
                reservation.status == ReservationStatus.booked &&
                (reservation.tableId == table.id ||
                    reservation.tableNumber == table.number),
          )
          .toList()
        ..sort((a, b) => a.dateTime.compareTo(b.dateTime));

  if (matches.isEmpty) {
    return null;
  }

  final now = DateTime.now();

  for (final reservation in matches) {
    if (!reservation.dateTime.isBefore(now)) {
      return reservation;
    }
  }

  // Keep showing the most recent booking if staff has not yet updated
  // its lifecycle status. This matches the Tables screen behavior.
  return matches.last;
}

class _ReservationDetailsCard extends StatelessWidget {
  const _ReservationDetailsCard({required this.reservation});

  final Reservation reservation;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final dateText = DateFormat(
      'dd MMM yyyy • h:mm a',
    ).format(reservation.dateTime);
    final guestText = reservation.guestCount == 1
        ? '1 guest'
        : '${reservation.guestCount} guests';

    return Card(
      color: Color.alphaBlend(
        Colors.amber.withValues(alpha: 0.18),
        scheme.surface,
      ),
      surfaceTintColor: Colors.transparent,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: 0.24),
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.event_outlined,
                    color: Colors.amber.shade900,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Reservation',
                    style: Theme.of(context).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const StatusChip('Reserved', icon: Icons.bookmark_outline),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 24,
              runSpacing: 12,
              children: [
                _ReservationDetail(
                  icon: Icons.person_outline,
                  label: 'Customer',
                  value: reservation.customerName.trim().isEmpty
                      ? 'Not provided'
                      : reservation.customerName.trim(),
                ),
                _ReservationDetail(
                  icon: Icons.groups_outlined,
                  label: 'Party size',
                  value: guestText,
                ),
                _ReservationDetail(
                  icon: Icons.calendar_month_outlined,
                  label: 'Date & time',
                  value: dateText,
                ),
                if (reservation.phone.trim().isNotEmpty)
                  _ReservationDetail(
                    icon: Icons.phone_outlined,
                    label: 'Phone',
                    value: reservation.phone.trim(),
                  ),
              ],
            ),
            if (reservation.notes.trim().isNotEmpty) ...[
              const SizedBox(height: 14),
              Divider(color: scheme.outlineVariant),
              const SizedBox(height: 10),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.notes_outlined,
                    size: 20,
                    color: scheme.onSurfaceVariant,
                  ),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      reservation.notes.trim(),
                      style: Theme.of(context).textTheme.bodyMedium,
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReservationDetail extends StatelessWidget {
  const _ReservationDetail({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SizedBox(
      width: 240,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: scheme.onSurfaceVariant),
          const SizedBox(width: 9),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(
                    context,
                  ).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _QrSessionCard extends ConsumerWidget {
  const _QrSessionCard({required this.table, required this.staff});

  final RestaurantTable table;
  final StaffMember? staff;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final token = table.activeQrSessionId;

    final link = _customerQrLink(token);

    final hasActiveSession = token != null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Customer QR Ordering',
              style: Theme.of(context).textTheme.titleLarge,
            ),

            const SizedBox(height: 6),

            const Text(
              'Start one table-specific session. The token is reused while '
              'it remains active and is closed after dine-in settlement.',
            ),

            const SizedBox(height: 12),

            if (!hasActiveSession)
              FilledButton.icon(
                onPressed: staff == null
                    ? null
                    : () async {
                        try {
                          await ref
                              .read(tableQrRepositoryProvider)
                              .startQrSession(table: table, staff: staff!);

                          if (!context.mounted) return;

                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text('QR ordering session started.'),
                            ),
                          );
                        } catch (e) {
                          if (context.mounted) {
                            await showError(context, e);
                          }
                        }
                      },
                icon: const Icon(Icons.qr_code_2),
                label: const Text('Start QR session'),
              )
            else ...[
              if (link != null)
                Wrap(
                  spacing: 20,
                  runSpacing: 16,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    QrImageView(data: link, size: 170),

                    SizedBox(
                      width: 420,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Scan the QR code or copy the customer ordering link.',
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),

                          const SizedBox(height: 14),

                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            children: [
                              FilledButton.tonalIcon(
                                onPressed: () async {
                                  await Clipboard.setData(
                                    ClipboardData(text: link),
                                  );
                                  if (!context.mounted) return;
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                      content: Text(
                                        'Customer ordering link copied.',
                                      ),
                                    ),
                                  );
                                },
                                icon: const Icon(Icons.copy_outlined),
                                label: const Text('Copy link'),
                              ),
                              _CloseQrSessionButton(token: token),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                )
              else
                _QrConfigurationRequired(token: token),
            ],
          ],
        ),
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.order});
  final FoodOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final itemsAsync = ref.watch(orderItemsProvider(order.id));
    final effective = order.effectiveStatus();
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Order ${order.id.length <= 8 ? order.id : order.id.substring(0, 8)}',
                    style: const TextStyle(fontWeight: FontWeight.bold),
                  ),
                ),
                StatusChip(prettyEnum(effective)),
              ],
            ),
            Text(
              'Source: ${prettyEnum(order.source)}${order.staffName == null ? '' : ' · ${order.staffName}'}',
            ),
            if (order.isReviewOpen())
              const Text('Customer review window still active.'),
            const SizedBox(height: 8),
            itemsAsync.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('$e'),
              data: (items) => OrderItemsView(items: items),
            ),
          ],
        ),
      ),
    );
  }
}

class _BillPreview extends ConsumerWidget {
  const _BillPreview({required this.table, required this.orders});
  final RestaurantTable table;
  final List<FoodOrder> orders;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final relevant = orders
        .where(
          (o) => o.status != OrderStatus.paid && o.status != OrderStatus.voided,
        )
        .toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: FutureBuilder<int>(
          future: _subtotal(ref, relevant),
          builder: (context, snapshot) {
            final subtotal = snapshot.data ?? 0;
            final settings =
                ref.watch(settingsProvider).value ?? const RestaurantSettings();
            final estimate = ref
                .read(billingServiceProvider)
                .calculate(
                  subtotalCents: subtotal,
                  settings: settings,
                  takeaway: false,
                );
            final reviewing = relevant.where((o) => o.isReviewOpen()).length;
            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Bill Preview',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                Text(
                  '${relevant.length} active/unpaid order(s) · $reviewing still in customer review',
                ),
                const Divider(),
                _moneyRow('Subtotal', estimate.subtotalCents),
                _moneyRow('Service charge', estimate.serviceChargeCents),
                _moneyRow('Service tax', estimate.serviceTaxCents),
                _moneyRow('Rounding', estimate.roundingCents),
                const Divider(),
                _moneyRow(
                  'Estimated total',
                  estimate.grandTotalCents,
                  bold: true,
                ),
              ],
            );
          },
        ),
      ),
    );
  }

  Future<int> _subtotal(WidgetRef ref, List<FoodOrder> values) async {
    var total = 0;
    for (final order in values) {
      total += await ref
          .read(orderRepositoryProvider)
          .orderSubtotalCents(order.id);
    }
    return total;
  }

  Widget _moneyRow(String label, int cents, {bool bold = false}) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null,
          ),
        ),
        Text(
          formatMoney(cents),
          style: bold ? const TextStyle(fontWeight: FontWeight.bold) : null,
        ),
      ],
    ),
  );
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
  const _PaymentDialog({required this.settings});
  final RestaurantSettings settings;

  @override
  State<_PaymentDialog> createState() => _PaymentDialogState();
}

class _PaymentDialogState extends State<_PaymentDialog> {
  PaymentMethod method = PaymentMethod.card;
  int discount = 0;
  final reason = TextEditingController();
  final cash = TextEditingController();

  @override
  void dispose() {
    reason.dispose();
    cash.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Settle table'),
    content: SizedBox(
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          DropdownButtonFormField<PaymentMethod>(
            initialValue: method,
            decoration: const InputDecoration(labelText: 'Payment method'),
            items: PaymentMethod.values
                .map(
                  (v) => DropdownMenuItem(value: v, child: Text(prettyEnum(v))),
                )
                .toList(),
            onChanged: (v) => setState(() => method = v ?? method),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<int>(
            initialValue: discount,
            decoration: const InputDecoration(labelText: 'Discount'),
            items: const [0, 10, 50, 100]
                .map((v) => DropdownMenuItem(value: v, child: Text('$v%')))
                .toList(),
            onChanged: (v) => setState(() => discount = v ?? 0),
          ),
          if (discount >= widget.settings.discountReasonThresholdPercent &&
              discount > 0) ...[
            const SizedBox(height: 12),
            TextField(
              controller: reason,
              decoration: const InputDecoration(
                labelText: 'Discount reason (required)',
              ),
            ),
          ],
          if (method == PaymentMethod.cash) ...[
            const SizedBox(height: 12),
            TextField(
              controller: cash,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Cash received (MYR)',
              ),
            ),
          ],
        ],
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () {
          if (discount >= widget.settings.discountReasonThresholdPercent &&
              discount > 0 &&
              reason.text.trim().isEmpty) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('A discount reason is required.')),
            );
            return;
          }
          final cashCents = method == PaymentMethod.cash
              ? ((double.tryParse(cash.text) ?? -1) * 100).round()
              : null;
          Navigator.pop(
            context,
            _PaymentDraft(
              method: method,
              discount: discount,
              reason: reason.text.trim().isEmpty ? null : reason.text.trim(),
              cashReceived: cashCents,
            ),
          );
        },
        child: const Text('Pay'),
      ),
    ],
  );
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
    return OutlinedButton.icon(
      onPressed: () async {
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
      icon: const Icon(Icons.close),
      label: const Text('Close QR session'),
    );
  }
}
