import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';

enum _ShiftFilter { all, open, closed }

enum _ShiftPeriodFilter { all, today, last7Days, thisMonth }

class ShiftClosingScreen extends ConsumerStatefulWidget {
  const ShiftClosingScreen({super.key});

  @override
  ConsumerState<ShiftClosingScreen> createState() => _ShiftClosingScreenState();
}

class _ShiftClosingScreenState extends ConsumerState<ShiftClosingScreen> {
  final search = TextEditingController();
  _ShiftFilter filter = _ShiftFilter.all;
  _ShiftPeriodFilter periodFilter = _ShiftPeriodFilter.all;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final sessions = ref.watch(cashDrawerSessionsProvider);
    final transactions = ref.watch(transactionsProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Shift Closing')),
      body: sessions.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (drawerSessions) => transactions.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (sales) {
            final now = DateTime.now();
            final q = search.text.trim().toLowerCase();
            final filtered = drawerSessions.where((session) {
              final statusMatches = switch (filter) {
                _ShiftFilter.all => true,
                _ShiftFilter.open => session.isOpen,
                _ShiftFilter.closed => !session.isOpen,
              };

              final periodMatches = switch (periodFilter) {
                _ShiftPeriodFilter.all => true,
                _ShiftPeriodFilter.today =>
                  session.openedAt.year == now.year &&
                      session.openedAt.month == now.month &&
                      session.openedAt.day == now.day,
                _ShiftPeriodFilter.last7Days => !session.openedAt.isBefore(
                  DateTime(
                    now.year,
                    now.month,
                    now.day,
                  ).subtract(const Duration(days: 6)),
                ),
                _ShiftPeriodFilter.thisMonth =>
                  session.openedAt.year == now.year &&
                      session.openedAt.month == now.month,
              };

              if (!statusMatches || !periodMatches) return false;
              if (q.isEmpty) return true;

              final searchable = [
                session.id,
                session.openedByStaffName,
                session.closedByStaffName ?? '',
                session.isOpen ? 'open' : 'closed',
                DateFormat.yMMMd().add_jm().format(session.openedAt),
                if (session.closedAt != null)
                  DateFormat.yMMMd().add_jm().format(session.closedAt!),
                formatMoney(session.openingFloatCents),
                if (session.expectedCashCents != null)
                  formatMoney(session.expectedCashCents!),
                if (session.countedCashCents != null)
                  formatMoney(session.countedCashCents!),
                if (session.differenceCents != null)
                  formatMoney(session.differenceCents!),
              ].join(' ').toLowerCase();

              return searchable.contains(q);
            }).toList();

            final closedSessions = drawerSessions
                .where((session) => !session.isOpen)
                .toList();
            final totalDifference = closedSessions.fold<int>(
              0,
              (sum, session) => sum + (session.differenceCents ?? 0),
            );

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
                      _ShiftSummary(
                        total: drawerSessions.length,
                        open: drawerSessions.where((s) => s.isOpen).length,
                        closed: closedSessions.length,
                        differenceCents: totalDifference,
                      ),
                      const SizedBox(height: 16),
                      _ShiftFilters(
                        search: search,
                        statusFilter: filter,
                        periodFilter: periodFilter,
                        onSearchChanged: () => setState(() {}),
                        onStatusChanged: (value) =>
                            setState(() => filter = value),
                        onPeriodChanged: (value) =>
                            setState(() => periodFilter = value),
                        onCashDrawer: () => context.go('/cash-drawer'),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Drawer Sessions',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          Text(
                            '${filtered.length} of ${drawerSessions.length} shown',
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
                        const _ShiftEmptyState()
                      else
                        Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: [
                            for (final session in filtered)
                              SizedBox(
                                width: cardWidth,
                                child: _ShiftCard(
                                  session: session,
                                  transactions: _transactionsForSession(
                                    session,
                                    sales,
                                  ),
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
      ),
    );
  }

  List<TransactionRecord> _transactionsForSession(
    CashDrawerSession session,
    List<TransactionRecord> transactions,
  ) {
    final end = session.closedAt ?? DateTime.now();
    return transactions.where((transaction) {
      return !transaction.createdAt.isBefore(session.openedAt) &&
          !transaction.createdAt.isAfter(end);
    }).toList();
  }
}

class _ShiftFilters extends StatelessWidget {
  const _ShiftFilters({
    required this.search,
    required this.statusFilter,
    required this.periodFilter,
    required this.onSearchChanged,
    required this.onStatusChanged,
    required this.onPeriodChanged,
    required this.onCashDrawer,
  });

  final TextEditingController search;
  final _ShiftFilter statusFilter;
  final _ShiftPeriodFilter periodFilter;
  final VoidCallback onSearchChanged;
  final ValueChanged<_ShiftFilter> onStatusChanged;
  final ValueChanged<_ShiftPeriodFilter> onPeriodChanged;
  final VoidCallback onCashDrawer;

  @override
  Widget build(BuildContext context) {
    final searchField = TextField(
      controller: search,
      decoration: InputDecoration(
        prefixIcon: const Icon(Icons.search),
        labelText: 'Search drawer sessions',
        hintText: 'Session, staff, date or amount',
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

    final statusField = DropdownButtonFormField<_ShiftFilter>(
      isExpanded: true,
      initialValue: statusFilter,
      decoration: const InputDecoration(labelText: 'Status'),
      items: const [
        DropdownMenuItem(value: _ShiftFilter.all, child: Text('All')),
        DropdownMenuItem(value: _ShiftFilter.open, child: Text('Open')),
        DropdownMenuItem(value: _ShiftFilter.closed, child: Text('Closed')),
      ],
      onChanged: (value) {
        if (value != null) onStatusChanged(value);
      },
    );

    final periodField = DropdownButtonFormField<_ShiftPeriodFilter>(
      isExpanded: true,
      initialValue: periodFilter,
      decoration: const InputDecoration(labelText: 'Period'),
      items: const [
        DropdownMenuItem(
          value: _ShiftPeriodFilter.all,
          child: Text('All dates'),
        ),
        DropdownMenuItem(value: _ShiftPeriodFilter.today, child: Text('Today')),
        DropdownMenuItem(
          value: _ShiftPeriodFilter.last7Days,
          child: Text('Last 7 days'),
        ),
        DropdownMenuItem(
          value: _ShiftPeriodFilter.thisMonth,
          child: Text('This month'),
        ),
      ],
      onChanged: (value) {
        if (value != null) onPeriodChanged(value);
      },
    );

    final cashDrawerButton = TextButton.icon(
      onPressed: onCashDrawer,
      icon: const Icon(Icons.point_of_sale_outlined),
      label: const Text('Cash Drawer'),
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 760;
        final statusWidth = compact ? 105.0 : 145.0;
        final periodWidth = compact ? 125.0 : 180.0;

        return Row(
          children: [
            Expanded(child: searchField),
            const SizedBox(width: 10),
            SizedBox(width: statusWidth, child: statusField),
            const SizedBox(width: 10),
            SizedBox(width: periodWidth, child: periodField),
            const SizedBox(width: 8),
            if (compact)
              IconButton(
                tooltip: 'Cash Drawer',
                onPressed: onCashDrawer,
                icon: const Icon(Icons.point_of_sale_outlined),
              )
            else
              cashDrawerButton,
          ],
        );
      },
    );
  }
}

class _ShiftSummary extends StatelessWidget {
  const _ShiftSummary({
    required this.total,
    required this.open,
    required this.closed,
    required this.differenceCents,
  });

  final int total;
  final int open;
  final int closed;
  final int differenceCents;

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
                child: Icon(
                  Icons.event_available_outlined,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Shift & Closing Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$total drawer session${total == 1 ? '' : 's'} recorded',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );
          final metrics = [
            _ShiftMetric(label: 'Open', value: '$open'),
            _ShiftMetric(label: 'Closed', value: '$closed'),
            _ShiftMetric(
              label: 'Net difference',
              value: formatMoney(differenceCents),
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

class _ShiftMetric extends StatelessWidget {
  const _ShiftMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _ShiftCard extends StatelessWidget {
  const _ShiftCard({required this.session, required this.transactions});

  final CashDrawerSession session;
  final List<TransactionRecord> transactions;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cashSales = transactions
        .where((transaction) => transaction.paymentMethod == PaymentMethod.cash)
        .fold<int>(
          0,
          (sum, transaction) => sum + transaction.billing.grandTotalCents,
        );
    final cardSales = transactions
        .where((transaction) => transaction.paymentMethod == PaymentMethod.card)
        .fold<int>(
          0,
          (sum, transaction) => sum + transaction.billing.grandTotalCents,
        );
    final totalSales = cashSales + cardSales;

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
                    color: session.isOpen
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    session.isOpen
                        ? Icons.lock_open_outlined
                        : Icons.lock_outline,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        session.isOpen ? 'Open Shift' : 'Closed Shift',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        DateFormat.yMMMd().add_jm().format(session.openedAt),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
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
                    color: session.isOpen
                        ? scheme.primaryContainer
                        : scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    session.isOpen ? 'ACTIVE' : 'CLOSED',
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            _ShiftInfoRow(label: 'Opened by', value: session.openedByStaffName),
            if (session.closedAt != null) ...[
              const SizedBox(height: 7),
              _ShiftInfoRow(
                label: 'Closed',
                value: DateFormat.yMMMd().add_jm().format(session.closedAt!),
              ),
              if (session.closedByStaffName?.trim().isNotEmpty == true) ...[
                const SizedBox(height: 7),
                _ShiftInfoRow(
                  label: 'Closed by',
                  value: session.closedByStaffName!,
                ),
              ],
            ],
            const SizedBox(height: 12),
            _ShiftMoneyRow(
              label: 'Opening float',
              cents: session.openingFloatCents,
            ),
            _ShiftMoneyRow(label: 'Sales', cents: totalSales, strong: true),
            _ShiftMoneyRow(label: 'Cash sales', cents: cashSales),
            _ShiftMoneyRow(label: 'Card sales', cents: cardSales),
            if (session.expectedCashCents != null)
              _ShiftMoneyRow(
                label: 'Expected cash',
                cents: session.expectedCashCents!,
              ),
            if (session.countedCashCents != null)
              _ShiftMoneyRow(
                label: 'Counted cash',
                cents: session.countedCashCents!,
              ),
            if (session.differenceCents != null)
              _ShiftMoneyRow(
                label: 'Difference',
                cents: session.differenceCents!,
                strong: true,
              ),
            const SizedBox(height: 6),
            Text(
              '${transactions.length} transaction${transactions.length == 1 ? '' : 's'} during this shift',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _ShiftInfoRow extends StatelessWidget {
  const _ShiftInfoRow({required this.label, required this.value});
  final String label;
  final String value;
  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 82,
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      Expanded(child: Text(value)),
    ],
  );
}

class _ShiftMoneyRow extends StatelessWidget {
  const _ShiftMoneyRow({
    required this.label,
    required this.cents,
    this.strong = false,
  });
  final String label;
  final int cents;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          formatMoney(cents),
          style: strong ? const TextStyle(fontWeight: FontWeight.w800) : null,
        ),
      ],
    ),
  );
}

class _ShiftEmptyState extends StatelessWidget {
  const _ShiftEmptyState();
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(
            Icons.event_available_outlined,
            size: 48,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No drawer sessions found',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Open and close the Cash Drawer to build shift history.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
