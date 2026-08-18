import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class TransactionsScreen extends ConsumerWidget {
  const TransactionsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transactions = ref.watch(transactionsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Transactions')),
      body: transactions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => items.isEmpty
            ? const Center(child: Text('No completed transactions yet.'))
            : ListView.separated(
                padding: const EdgeInsets.all(16),
                itemCount: items.length,
                separatorBuilder: (_, _) => const SizedBox(height: 8),
                itemBuilder: (_, i) {
                  final tx = items[i];
                  return Card(
                    child: ListTile(
                      leading: Icon(
                        tx.paymentMethod == PaymentMethod.cash
                            ? Icons.payments_outlined
                            : Icons.credit_card,
                      ),
                      title: Text(
                        '${formatMoney(tx.billing.grandTotalCents)} · ${tx.orderType}',
                      ),
                      subtitle: Text(
                        '${DateFormat.yMMMd().add_jm().format(tx.createdAt)} · ${tx.staffName}\nTransaction ${_short(tx.id)}',
                      ),
                      isThreeLine: true,
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => showDialog<void>(
                        context: context,
                        builder: (_) => _ReceiptDialog(tx),
                      ),
                    ),
                  );
                },
              ),
      ),
    );
  }

  String _short(String id) => id.length <= 10 ? id : id.substring(0, 10);
}

class _ReceiptDialog extends ConsumerWidget {
  const _ReceiptDialog(this.tx);
  final TransactionRecord tx;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings =
        ref.watch(settingsProvider).value ?? const RestaurantSettings();
    return AlertDialog(
      title: Text(settings.restaurantName),
      content: SizedBox(
        width: 560,
        height: 600,
        child: ListView(
          children: [
            if (settings.address.isNotEmpty) Text(settings.address),
            if (settings.phone.isNotEmpty) Text(settings.phone),
            const Divider(),
            Text('Receipt / transaction: ${tx.id}'),
            Text('Date: ${DateFormat.yMMMd().add_jm().format(tx.createdAt)}'),
            Text('Cashier: ${tx.staffName}'),
            Text('Order type: ${tx.orderType}'),
            Text('Payment: ${prettyEnum(tx.paymentMethod)}'),
            const SizedBox(height: 12),
            for (final orderId in tx.orderIds) ...[
              Text(
                'Order ${_short(orderId)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              _ReceiptOrderItems(orderId),
              const SizedBox(height: 8),
            ],
            const Divider(),
            _row('Subtotal', tx.billing.subtotalCents),
            _row(
              'Discount ${tx.billing.discountPercent}%',
              -tx.billing.discountCents,
            ),
            _row('Service charge', tx.billing.serviceChargeCents),
            _row('Service tax', tx.billing.serviceTaxCents),
            _row('Takeaway charge', tx.billing.takeawayChargeCents),
            _row('Rounding', tx.billing.roundingCents),
            const Divider(),
            _row('Grand total', tx.billing.grandTotalCents, bold: true),
            if (tx.cashReceivedCents != null)
              _row('Cash received', tx.cashReceivedCents!),
            if (tx.changeCents != null) _row('Change', tx.changeCents!),
            if (tx.billing.discountReason?.isNotEmpty ?? false)
              Text('Discount reason: ${tx.billing.discountReason}'),
            const SizedBox(height: 16),
            Text(settings.receiptFooter, textAlign: TextAlign.center),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Return'),
        ),
      ],
    );
  }

  String _short(String id) => id.length <= 10 ? id : id.substring(0, 10);

  Widget _row(String label, int cents, {bool bold = false}) => Padding(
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

class _ReceiptOrderItems extends ConsumerWidget {
  const _ReceiptOrderItems(this.orderId);
  final String orderId;

  @override
  Widget build(BuildContext context, WidgetRef ref) => ref
      .watch(orderItemsProvider(orderId))
      .when(
        loading: () => const LinearProgressIndicator(),
        error: (e, _) => Text('$e'),
        data: (items) => OrderItemsView(items: items, compact: true),
      );
}
