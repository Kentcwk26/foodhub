import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'receipt_preview_dialog.dart';

enum _TransactionPaymentFilter { all, cash, card }

enum _TransactionOrderTypeFilter { all, dineIn, takeaway, mixed }

class TransactionsScreen extends ConsumerStatefulWidget {
  const TransactionsScreen({super.key});

  @override
  ConsumerState<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends ConsumerState<TransactionsScreen> {
  final search = TextEditingController();
  _TransactionPaymentFilter paymentFilter = _TransactionPaymentFilter.all;
  _TransactionOrderTypeFilter orderTypeFilter = _TransactionOrderTypeFilter.all;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final transactions = ref.watch(transactionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Transactions')),
      body: transactions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          if (items.isEmpty) {
            return const _TransactionsEmptyState();
          }

          final q = search.text.trim().toLowerCase();
          final filtered = items.where((tx) {
            final paymentMatches = switch (paymentFilter) {
              _TransactionPaymentFilter.all => true,
              _TransactionPaymentFilter.cash =>
                tx.paymentMethod == PaymentMethod.cash,
              _TransactionPaymentFilter.card =>
                tx.paymentMethod == PaymentMethod.card,
            };

            final orderTypeMatches = switch (orderTypeFilter) {
              _TransactionOrderTypeFilter.all => true,
              _TransactionOrderTypeFilter.dineIn => tx.orderType == 'dineIn',
              _TransactionOrderTypeFilter.takeaway =>
                tx.orderType == 'takeaway',
              _TransactionOrderTypeFilter.mixed =>
                tx.orderType == 'dineIn+takeaway',
            };

            if (!paymentMatches || !orderTypeMatches) return false;
            if (q.isEmpty) return true;

            final searchable = [
              tx.id,
              tx.staffName,
              tx.paymentMethod.name,
              tx.orderType,
              _displayOrderType(tx.orderType),
              DateFormat.yMMMd().add_jm().format(tx.createdAt),
              formatMoney(tx.billing.grandTotalCents),
              ...tx.orderIds,
            ].join(' ').toLowerCase();

            return searchable.contains(q);
          }).toList();

          final totalSales = items.fold<int>(
            0,
            (sum, tx) => sum + tx.billing.grandTotalCents,
          );
          final cashSales = items
              .where((tx) => tx.paymentMethod == PaymentMethod.cash)
              .fold<int>(0, (sum, tx) => sum + tx.billing.grandTotalCents);
          final cardSales = items
              .where((tx) => tx.paymentMethod == PaymentMethod.card)
              .fold<int>(0, (sum, tx) => sum + tx.billing.grandTotalCents);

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
                    _TransactionSummary(
                      count: items.length,
                      totalSales: totalSales,
                      cashSales: cashSales,
                      cardSales: cardSales,
                    ),
                    const SizedBox(height: 16),
                    _TransactionFilters(
                      search: search,
                      paymentFilter: paymentFilter,
                      orderTypeFilter: orderTypeFilter,
                      onSearchChanged: () => setState(() {}),
                      onPaymentChanged: (value) =>
                          setState(() => paymentFilter = value),
                      onOrderTypeChanged: (value) =>
                          setState(() => orderTypeFilter = value),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Completed Transactions',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        Text(
                          '${filtered.length} of ${items.length} shown',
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
                      const _TransactionFilterEmptyState()
                    else
                      Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final tx in filtered)
                            SizedBox(
                              width: cardWidth,
                              child: _TransactionCard(
                                tx: tx,
                                onOpen: () {
                                  showReceiptPreview(context, transaction: tx);
                                },
                              ),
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

class _TransactionFilters extends StatelessWidget {
  const _TransactionFilters({
    required this.search,
    required this.paymentFilter,
    required this.orderTypeFilter,
    required this.onSearchChanged,
    required this.onPaymentChanged,
    required this.onOrderTypeChanged,
  });

  final TextEditingController search;
  final _TransactionPaymentFilter paymentFilter;
  final _TransactionOrderTypeFilter orderTypeFilter;
  final VoidCallback onSearchChanged;
  final ValueChanged<_TransactionPaymentFilter> onPaymentChanged;
  final ValueChanged<_TransactionOrderTypeFilter> onOrderTypeChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchField = TextField(
          controller: search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Search transactions',
            hintText: 'Transaction ID, staff, order type, date or amount',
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

        final paymentField = DropdownButtonFormField<_TransactionPaymentFilter>(
          isExpanded: true,
          initialValue: paymentFilter,
          decoration: const InputDecoration(labelText: 'Payment'),
          items: const [
            DropdownMenuItem(
              value: _TransactionPaymentFilter.all,
              child: Text('All payments'),
            ),
            DropdownMenuItem(
              value: _TransactionPaymentFilter.cash,
              child: Text('Cash'),
            ),
            DropdownMenuItem(
              value: _TransactionPaymentFilter.card,
              child: Text('Card'),
            ),
          ],
          onChanged: (value) {
            if (value != null) onPaymentChanged(value);
          },
        );

        final orderTypeField =
            DropdownButtonFormField<_TransactionOrderTypeFilter>(
              isExpanded: true,
              initialValue: orderTypeFilter,
              decoration: const InputDecoration(labelText: 'Order type'),
              items: const [
                DropdownMenuItem(
                  value: _TransactionOrderTypeFilter.all,
                  child: Text('All types'),
                ),
                DropdownMenuItem(
                  value: _TransactionOrderTypeFilter.dineIn,
                  child: Text('Dine In'),
                ),
                DropdownMenuItem(
                  value: _TransactionOrderTypeFilter.takeaway,
                  child: Text('TakeAway'),
                ),
                DropdownMenuItem(
                  value: _TransactionOrderTypeFilter.mixed,
                  child: Text('Dine In and TakeAway'),
                ),
              ],
              onChanged: (value) {
                if (value != null) onOrderTypeChanged(value);
              },
            );

        final paymentWidth = constraints.maxWidth < 760 ? 135.0 : 180.0;
        final orderTypeWidth = constraints.maxWidth < 760 ? 145.0 : 200.0;

        return Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: 10),
            SizedBox(width: paymentWidth, child: paymentField),
            const SizedBox(width: 10),
            SizedBox(width: orderTypeWidth, child: orderTypeField),
          ],
        );
      },
    );
  }
}

class _TransactionFilterEmptyState extends StatelessWidget {
  const _TransactionFilterEmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 48),
      child: Column(
        children: [
          Icon(Icons.search_off, size: 46, color: scheme.onSurfaceVariant),
          const SizedBox(height: 10),
          Text(
            'No matching transactions',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Try another search or filter.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _TransactionSummary extends StatelessWidget {
  const _TransactionSummary({
    required this.count,
    required this.totalSales,
    required this.cashSales,
    required this.cardSales,
  });

  final int count;
  final int totalSales;
  final int cashSales;
  final int cardSales;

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
                child: Icon(
                  Icons.receipt_long_outlined,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Sales Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$count completed transaction${count == 1 ? '' : 's'}',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );

          final metricWidgets = [
            _SummaryMetric(
              label: 'Total sales',
              value: formatMoney(totalSales),
              icon: Icons.payments_outlined,
            ),
            _SummaryMetric(
              label: 'Cash',
              value: formatMoney(cashSales),
              icon: Icons.money_outlined,
            ),
            _SummaryMetric(
              label: 'Card',
              value: formatMoney(cardSales),
              icon: Icons.credit_card,
            ),
          ];

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                metricWidgets[0],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: metricWidgets[1]),
                    const SizedBox(width: 8),
                    Expanded(child: metricWidgets[2]),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 24),
              for (var i = 0; i < metricWidgets.length; i++) ...[
                Expanded(flex: 2, child: metricWidgets[i]),
                if (i != metricWidgets.length - 1) const SizedBox(width: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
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
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  label,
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

class _TransactionCard extends StatelessWidget {
  const _TransactionCard({required this.tx, required this.onOpen});

  final TransactionRecord tx;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cash = tx.paymentMethod == PaymentMethod.cash;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onOpen,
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
                      color: cash
                          ? scheme.secondaryContainer
                          : scheme.tertiaryContainer,
                      borderRadius: BorderRadius.circular(13),
                    ),
                    child: Icon(
                      cash ? Icons.payments_outlined : Icons.credit_card,
                    ),
                  ),
                  const SizedBox(width: 11),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          formatMoney(tx.billing.grandTotalCents),
                          style: Theme.of(context).textTheme.titleLarge
                              ?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Transaction ${_short(tx.id)}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const Divider(height: 22),
              _TransactionMetaRow(
                icon: Icons.schedule_outlined,
                text: DateFormat.yMMMd().add_jm().format(tx.createdAt),
              ),
              const SizedBox(height: 7),
              _TransactionMetaRow(
                icon: Icons.person_outline,
                text: tx.staffName,
              ),
              const SizedBox(height: 7),
              _TransactionMetaRow(
                icon: Icons.restaurant_outlined,
                text: _displayOrderType(tx.orderType),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _short(String id) => id.length <= 10 ? id : id.substring(0, 10);
}

class _TransactionMetaRow extends StatelessWidget {
  const _TransactionMetaRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, size: 16, color: scheme.onSurfaceVariant),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
      ],
    );
  }
}

class _TransactionsEmptyState extends StatelessWidget {
  const _TransactionsEmptyState();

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
                Icons.receipt_long_outlined,
                size: 36,
                color: scheme.onPrimaryContainer,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'No completed transactions yet',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              'Completed cash and card payments will appear here.',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

String _displayOrderType(String orderType) {
  return switch (orderType) {
    'dineIn' => 'Dine In',
    'takeaway' => 'TakeAway',
    'dineIn+takeaway' => 'Dine In and TakeAway',
    _ => orderType,
  };
}
