import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../data/repositories/operations_repository.dart';
import '../../providers/providers.dart';

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});
  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  DateTime day = DateTime.now();
  int refresh = 0;

  @override
  Widget build(BuildContext context) {
    final future = ref.read(operationsRepositoryProvider).reportFor(day);
    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilledButton.tonal(
                onPressed: () => setState(() => day = DateTime.now()),
                child: const Text('Today'),
              ),
              FilledButton.tonal(
                onPressed: () => setState(
                  () => day = DateTime.now().subtract(const Duration(days: 1)),
                ),
                child: const Text('Yesterday'),
              ),
              OutlinedButton.icon(
                onPressed: () async {
                  final d = await showDatePicker(
                    context: context,
                    initialDate: day,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now(),
                  );
                  if (d != null) setState(() => day = d);
                },
                icon: const Icon(Icons.calendar_month),
                label: Text(DateFormat.yMMMd().format(day)),
              ),
              IconButton(
                onPressed: () => setState(() => refresh++),
                icon: const Icon(Icons.refresh),
                tooltip: 'Refresh',
              ),
            ],
          ),
          const SizedBox(height: 16),
          FutureBuilder<DailyReport>(
            key: ValueKey('${day.toIso8601String()}-$refresh'),
            future: future,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snap.hasError) {
                return Text('Could not build report: ${snap.error}');
              }
              final r = snap.data!;
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      _Metric('Collected', formatMoney(r.totalCollectedCents)),
                      _Metric('Transactions', '${r.transactionCount}'),
                      _Metric('Paid orders', '${r.paidOrderCount}'),
                      _Metric(
                        'Average transaction',
                        formatMoney(r.averageTransactionCents),
                      ),
                      _Metric('Complimentary', '${r.complimentaryCount}'),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _Section('Billing analysis', [
                    _row('Menu subtotal', r.menuSubtotalCents),
                    _row('Discounts', -r.discountCents),
                    _row('Service charge', r.serviceChargeCents),
                    _row('Service tax', r.serviceTaxCents),
                    _row('Takeaway charge', r.takeawayChargeCents),
                    _row('Net rounding', r.roundingCents),
                    _row('Collected total', r.totalCollectedCents, bold: true),
                  ]),
                  const SizedBox(height: 14),
                  _Section('Payment mix', [
                    _row(
                      'Cash · ${r.cashTransactionCount} tx',
                      r.cashSalesCents,
                    ),
                    _row(
                      'Card · ${r.cardTransactionCount} tx',
                      r.cardSalesCents,
                    ),
                  ]),
                  const SizedBox(height: 14),
                  _Section('Cash drawer reconciliation', [
                    Text('${r.closedDrawerCount} drawer session(s) closed'),
                    _row('Summed differences', r.drawerDifferenceCents),
                  ]),
                  const SizedBox(height: 14),
                  _Section('Top 10 best sellers', [
                    if (r.bestSellers.isEmpty)
                      const Text('No paid order items for this date.'),
                    for (var i = 0; i < r.bestSellers.length; i++)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        leading: CircleAvatar(child: Text('${i + 1}')),
                        title: Text(r.bestSellers[i].name),
                        subtitle: Text('${r.bestSellers[i].quantity} sold'),
                        trailing: Text(
                          formatMoney(r.bestSellers[i].revenueCents),
                        ),
                      ),
                  ]),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  static Widget _row(String label, int cents, {bool bold = false}) => Row(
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
  );
}

class _Metric extends StatelessWidget {
  const _Metric(this.label, this.value);
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => SizedBox(
    width: 190,
    child: Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(label),
            const SizedBox(height: 4),
            Text(value, style: Theme.of(context).textTheme.headlineSmall),
          ],
        ),
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section(this.title, this.children);
  final String title;
  final List<Widget> children;
  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(title, style: Theme.of(context).textTheme.titleLarge),
          const Divider(),
          ...children.map(
            (w) => Padding(
              padding: const EdgeInsets.symmetric(vertical: 3),
              child: w,
            ),
          ),
        ],
      ),
    ),
  );
}
