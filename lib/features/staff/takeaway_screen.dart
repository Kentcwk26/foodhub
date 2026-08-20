import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'order_builder_dialog.dart';
import 'staff_helpers.dart';

class TakeawayScreen extends ConsumerWidget {
  const TakeawayScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(takeawayOrdersProvider);
    final menu = ref.watch(availableMenuItemsProvider).value;
    final categories =
        ref.watch(menuCategoriesProvider).value ?? const <MenuCategory>[];
    final staff = ref.watch(staffSessionProvider);
    final settings = ref.watch(settingsProvider).value;
    return Scaffold(
      appBar: AppBar(title: const Text('Takeaway')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: menu == null || staff == null
            ? null
            : () async {
                final draft = await showStaffOrderBuilder(
                  context,
                  menu: menu,
                  categories: categories,
                  askCustomerName: true,
                  title: 'New takeaway order',
                );
                if (draft == null || !context.mounted) return;
                try {
                  await ref
                      .read(orderRepositoryProvider)
                      .createTakeawayOrder(
                        staff: staff,
                        lines: draft.lines,
                        customerName: draft.customerName,
                      );
                } catch (e) {
                  await showError(context, e);
                }
              },
        icon: const Icon(Icons.add_shopping_cart),
        label: const Text('New Takeaway'),
      ),
      body: orders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => ListView(
          padding: EdgeInsets.zero,
          children: [
            Padding(
              padding: EdgeInsets.fromLTRB(
                context.isCompact ? 16 : 24,
                8,
                context.isCompact ? 16 : 24,
                96,
              ),
              child: items.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: Text('No takeaway orders.')),
                    )
                  : Column(
                      children: [
                        for (final order in items)
                          _TakeawayCard(
                            order: order,
                            staff: staff,
                            settings: settings,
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

class _TakeawayCard extends ConsumerWidget {
  const _TakeawayCard({
    required this.order,
    required this.staff,
    required this.settings,
  });
  final FoodOrder order;
  final StaffMember? staff;
  final RestaurantSettings? settings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(orderItemsProvider(order.id));
    final status = order.effectiveStatus();
    return Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Takeaway #${order.takeawayNumber ?? '-'}${order.customerName == null ? '' : ' · ${order.customerName}'}',
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                StatusChip(prettyEnum(status)),
              ],
            ),
            const SizedBox(height: 8),
            items.when(
              loading: () => const LinearProgressIndicator(),
              error: (e, _) => Text('$e'),
              data: (lines) => OrderItemsView(items: lines),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                if (status == OrderStatus.confirmed)
                  OutlinedButton(
                    onPressed: () => _run(
                      context,
                      () =>
                          ref.read(orderRepositoryProvider).markReady(order.id),
                    ),
                    child: const Text('Mark Ready'),
                  ),
                if (status == OrderStatus.ready)
                  FilledButton(
                    onPressed: () => _run(
                      context,
                      () => ref
                          .read(orderRepositoryProvider)
                          .collectTakeaway(order.id),
                    ),
                    child: const Text('Mark Collected'),
                  ),
                if (status == OrderStatus.served &&
                    staff != null &&
                    settings != null)
                  FilledButton.icon(
                    onPressed: () => _pay(context, ref),
                    icon: const Icon(Icons.payment),
                    label: const Text('Pay'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pay(BuildContext context, WidgetRef ref) async {
    final draft = await showDialog<_TakeawayPayment>(
      context: context,
      builder: (_) => _TakeawayPaymentDialog(settings: settings!),
    );
    if (draft == null || !context.mounted) return;
    try {
      final tx = await ref
          .read(cashTransactionRepositoryProvider)
          .payTakeaway(
            orderId: order.id,
            staff: staff!,
            settings: settings!,
            paymentMethod: draft.method,
            discountPercent: draft.discount,
            discountReason: draft.reason,
            cashReceivedCents: draft.cashReceived,
          );
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Paid ${formatMoney(tx.billing.grandTotalCents)}'),
          ),
        );
      }
    } catch (e) {
      await showError(context, e);
    }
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
}

class _TakeawayPayment {
  const _TakeawayPayment(
    this.method,
    this.discount,
    this.reason,
    this.cashReceived,
  );
  final PaymentMethod method;
  final int discount;
  final String? reason;
  final int? cashReceived;
}

class _TakeawayPaymentDialog extends StatefulWidget {
  const _TakeawayPaymentDialog({required this.settings});
  final RestaurantSettings settings;
  @override
  State<_TakeawayPaymentDialog> createState() => _TakeawayPaymentDialogState();
}

class _TakeawayPaymentDialogState extends State<_TakeawayPaymentDialog> {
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
    title: const Text('Takeaway payment'),
    content: SizedBox(
      width: 400,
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
          const SizedBox(height: 10),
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
            const SizedBox(height: 10),
            TextField(
              controller: reason,
              decoration: const InputDecoration(labelText: 'Discount reason'),
            ),
          ],
          if (method == PaymentMethod.cash) ...[
            const SizedBox(height: 10),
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
          final needsReason =
              discount >= widget.settings.discountReasonThresholdPercent &&
              discount > 0;
          if (needsReason && reason.text.trim().isEmpty) return;
          final cents = method == PaymentMethod.cash
              ? ((double.tryParse(cash.text) ?? -1) * 100).round()
              : null;
          Navigator.pop(
            context,
            _TakeawayPayment(
              method,
              discount,
              reason.text.trim().isEmpty ? null : reason.text.trim(),
              cents,
            ),
          );
        },
        child: const Text('Pay'),
      ),
    ],
  );
}
