import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../data/repositories/operations_repository.dart';
import '../../providers/providers.dart';

enum _ReportPreset {
  today,
  yesterday,
  thisWeek,
  recentWeeks,
  thisMonth,
  lastMonth,
  customDay,
}

class _ReportWindow {
  const _ReportWindow({
    required this.title,
    required this.start,
    required this.endExclusive,
    required this.previousStart,
    required this.previousEndExclusive,
    required this.comparisonLabel,
  });

  final String title;
  final DateTime start;
  final DateTime endExclusive;
  final DateTime previousStart;
  final DateTime previousEndExclusive;
  final String comparisonLabel;

  String get rangeLabel => _formatDateRange(start, endExclusive);
  String get previousRangeLabel =>
      _formatDateRange(previousStart, previousEndExclusive);
}

class _ReportBundle {
  const _ReportBundle({required this.current, required this.previous});

  final DailyReport current;
  final DailyReport previous;
}

class ReportsScreen extends ConsumerStatefulWidget {
  const ReportsScreen({super.key});

  @override
  ConsumerState<ReportsScreen> createState() => _ReportsScreenState();
}

class _ReportsScreenState extends ConsumerState<ReportsScreen> {
  _ReportPreset preset = _ReportPreset.today;
  DateTime customDay = DateTime.now();
  int refresh = 0;

  @override
  Widget build(BuildContext context) {
    final window = _windowFor(
      preset: preset,
      customDay: customDay,
      now: DateTime.now(),
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Reports')),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final horizontalPadding = constraints.maxWidth < 600 ? 12.0 : 18.0;

          return SingleChildScrollView(
            padding: EdgeInsets.fromLTRB(
              horizontalPadding,
              16,
              horizontalPadding,
              28,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1440),
                child: FutureBuilder<_ReportBundle>(
                  key: ValueKey(
                    '${window.start.toIso8601String()}-'
                    '${window.endExclusive.toIso8601String()}-$refresh',
                  ),
                  future: _loadReports(window),
                  builder: (context, snapshot) {
                    if (snapshot.connectionState != ConnectionState.done) {
                      return const Padding(
                        padding: EdgeInsets.symmetric(vertical: 96),
                        child: Center(child: CircularProgressIndicator()),
                      );
                    }

                    if (snapshot.hasError) {
                      return _ReportErrorCard(
                        error: snapshot.error,
                        onRetry: () => setState(() => refresh++),
                      );
                    }

                    final bundle = snapshot.data!;

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _ReportOverview(window: window, report: bundle.current),
                        const SizedBox(height: 16),
                        _ReportDateControls(
                          preset: preset,
                          customDay: customDay,
                          onPresetSelected: (value) {
                            setState(() => preset = value);
                          },
                          onPickDate: () => _pickDate(context),
                          onRefresh: () => setState(() => refresh++),
                        ),
                        const SizedBox(height: 16),
                        _PeriodComparison(
                          current: bundle.current,
                          previous: bundle.previous,
                          window: window,
                        ),
                        const SizedBox(height: 16),
                        _ReportDetails(report: bundle.current),
                      ],
                    );
                  },
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<_ReportBundle> _loadReports(_ReportWindow window) async {
    final repository = ref.read(operationsRepositoryProvider);
    final reports = await Future.wait<DailyReport>([
      repository.reportForRange(
        start: window.start,
        endExclusive: window.endExclusive,
      ),
      repository.reportForRange(
        start: window.previousStart,
        endExclusive: window.previousEndExclusive,
      ),
    ]);

    return _ReportBundle(current: reports[0], previous: reports[1]);
  }

  Future<void> _pickDate(BuildContext context) async {
    final now = DateTime.now();
    final latest = DateTime(now.year, now.month, now.day);
    final initial = customDay.isAfter(latest) ? latest : customDay;
    final picked = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2020),
      lastDate: latest,
    );
    if (picked != null && mounted) {
      setState(() {
        customDay = picked;
        preset = _ReportPreset.customDay;
      });
    }
  }
}

class _ReportOverview extends StatelessWidget {
  const _ReportOverview({required this.window, required this.report});

  final _ReportWindow window;
  final DailyReport report;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metrics = [
      _ReportMetric(
        label: 'Collected',
        value: formatMoney(report.totalCollectedCents),
        icon: Icons.payments_outlined,
      ),
      _ReportMetric(
        label: 'Transactions',
        value: '${report.transactionCount}',
        icon: Icons.receipt_long_outlined,
      ),
      _ReportMetric(
        label: 'Paid orders',
        value: '${report.paidOrderCount}',
        icon: Icons.check_circle_outline,
      ),
      _ReportMetric(
        label: 'Average',
        value: formatMoney(report.averageTransactionCents),
        icon: Icons.insights_outlined,
      ),
      _ReportMetric(
        label: 'Complimentary',
        value: '${report.complimentaryCount}',
        icon: Icons.card_giftcard,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 900;

          final title = Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.analytics_outlined, color: scheme.onPrimary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      window.title,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      window.rangeLabel,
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
                metrics[0],
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: metrics[1]),
                    const SizedBox(width: 8),
                    Expanded(child: metrics[2]),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: metrics[3]),
                    const SizedBox(width: 8),
                    Expanded(child: metrics[4]),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 20),
              for (var i = 0; i < metrics.length; i++) ...[
                Expanded(flex: 2, child: metrics[i]),
                if (i != metrics.length - 1) const SizedBox(width: 9),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _ReportMetric extends StatelessWidget {
  const _ReportMetric({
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
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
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
          const SizedBox(width: 9),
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

class _ReportDateControls extends StatelessWidget {
  const _ReportDateControls({
    required this.preset,
    required this.customDay,
    required this.onPresetSelected,
    required this.onPickDate,
    required this.onRefresh,
  });

  final _ReportPreset preset;
  final DateTime customDay;
  final ValueChanged<_ReportPreset> onPresetSelected;
  final VoidCallback onPickDate;
  final VoidCallback onRefresh;

  @override
  Widget build(BuildContext context) {
    const options = [
      (_ReportPreset.today, 'Today'),
      (_ReportPreset.yesterday, 'Yesterday'),
      (_ReportPreset.thisWeek, 'This Week'),
      (_ReportPreset.recentWeeks, 'Recent Weeks'),
      (_ReportPreset.thisMonth, 'This Month'),
      (_ReportPreset.lastMonth, 'Last Month'),
    ];

    final filters = Wrap(
      spacing: 8,
      runSpacing: 8,
      children: [
        for (final option in options)
          ChoiceChip(
            label: Text(option.$2),
            selected: preset == option.$1,
            onSelected: (_) => onPresetSelected(option.$1),
          ),
      ],
    );

    final customDateButton = OutlinedButton.icon(
      onPressed: onPickDate,
      icon: const Icon(Icons.calendar_month_outlined),
      label: Text(
        preset == _ReportPreset.customDay
            ? DateFormat.yMMMd().format(customDay)
            : 'Custom date',
      ),
    );

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 800;

            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  filters,
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(child: customDateButton),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Refresh report',
                        onPressed: onRefresh,
                        icon: const Icon(Icons.refresh),
                      ),
                    ],
                  ),
                ],
              );
            }

            return Row(
              children: [
                Expanded(child: filters),
                const SizedBox(width: 12),
                customDateButton,
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Refresh report',
                  onPressed: onRefresh,
                  icon: const Icon(Icons.refresh),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _PeriodComparison extends StatelessWidget {
  const _PeriodComparison({
    required this.current,
    required this.previous,
    required this.window,
  });

  final DailyReport current;
  final DailyReport previous;
  final _ReportWindow window;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final metrics = [
      _ComparisonValue(
        label: 'Collected',
        currentValue: formatMoney(current.totalCollectedCents),
        previousValue: formatMoney(previous.totalCollectedCents),
        currentRaw: current.totalCollectedCents,
        previousRaw: previous.totalCollectedCents,
        icon: Icons.payments_outlined,
      ),
      _ComparisonValue(
        label: 'Transactions',
        currentValue: '${current.transactionCount}',
        previousValue: '${previous.transactionCount}',
        currentRaw: current.transactionCount,
        previousRaw: previous.transactionCount,
        icon: Icons.receipt_long_outlined,
      ),
      _ComparisonValue(
        label: 'Paid orders',
        currentValue: '${current.paidOrderCount}',
        previousValue: '${previous.paidOrderCount}',
        currentRaw: current.paidOrderCount,
        previousRaw: previous.paidOrderCount,
        icon: Icons.check_circle_outline,
      ),
      _ComparisonValue(
        label: 'Average',
        currentValue: formatMoney(current.averageTransactionCents),
        previousValue: formatMoney(previous.averageTransactionCents),
        currentRaw: current.averageTransactionCents,
        previousRaw: previous.averageTransactionCents,
        icon: Icons.insights_outlined,
      ),
    ];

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
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.compare_arrows_outlined,
                    size: 20,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Period Comparison',
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'vs ${window.comparisonLabel} · '
                        '${window.previousRangeLabel}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            LayoutBuilder(
              builder: (context, constraints) {
                const spacing = 10.0;
                final columns = constraints.maxWidth < 520
                    ? 1
                    : constraints.maxWidth < 900
                    ? 2
                    : 4;
                final itemWidth =
                    (constraints.maxWidth - spacing * (columns - 1)) / columns;

                return Wrap(
                  spacing: spacing,
                  runSpacing: spacing,
                  children: [
                    for (final metric in metrics)
                      SizedBox(
                        width: itemWidth,
                        child: _ComparisonMetric(value: metric),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}

class _ComparisonValue {
  const _ComparisonValue({
    required this.label,
    required this.currentValue,
    required this.previousValue,
    required this.currentRaw,
    required this.previousRaw,
    required this.icon,
  });

  final String label;
  final String currentValue;
  final String previousValue;
  final int currentRaw;
  final int previousRaw;
  final IconData icon;
}

class _ComparisonMetric extends StatelessWidget {
  const _ComparisonMetric({required this.value});

  final _ComparisonValue value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final change = _comparisonChange(value.currentRaw, value.previousRaw);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Container(
            width: 36,
            height: 36,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(value.icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value.label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value.currentValue,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 2),
                Text(
                  '${change.label} · was ${value.previousValue}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 6),
          Icon(change.icon, size: 18, color: scheme.onSurfaceVariant),
        ],
      ),
    );
  }
}

class _ComparisonChange {
  const _ComparisonChange({required this.label, required this.icon});

  final String label;
  final IconData icon;
}

_ComparisonChange _comparisonChange(int current, int previous) {
  if (current == previous) {
    return const _ComparisonChange(
      label: 'No change',
      icon: Icons.horizontal_rule,
    );
  }
  if (previous == 0) {
    return const _ComparisonChange(
      label: 'New activity',
      icon: Icons.trending_up,
    );
  }

  final percent = ((current - previous) / previous) * 100;
  final sign = percent > 0 ? '+' : '';
  return _ComparisonChange(
    label: '$sign${percent.toStringAsFixed(1)}%',
    icon: percent > 0 ? Icons.trending_up : Icons.trending_down,
  );
}

class _ReportDetails extends StatelessWidget {
  const _ReportDetails({required this.report});

  final DailyReport report;

  @override
  Widget build(BuildContext context) {
    final billing = _ReportSection(
      title: 'Billing Analysis',
      icon: Icons.calculate_outlined,
      children: [
        _MoneyRow('Menu subtotal', report.menuSubtotalCents),
        _MoneyRow('Discounts', -report.discountCents),
        _MoneyRow('Service charge', report.serviceChargeCents),
        _MoneyRow('Service tax', report.serviceTaxCents),
        _MoneyRow('Takeaway charge', report.takeawayChargeCents),
        _MoneyRow('Net rounding', report.roundingCents),
        const Divider(),
        _MoneyRow('Collected total', report.totalCollectedCents, strong: true),
      ],
    );

    final payments = _ReportSection(
      title: 'Payment Mix',
      icon: Icons.credit_card_outlined,
      children: [
        _MoneyRow(
          'Cash · ${report.cashTransactionCount} tx',
          report.cashSalesCents,
        ),
        _MoneyRow(
          'Card · ${report.cardTransactionCount} tx',
          report.cardSalesCents,
        ),
      ],
    );

    final drawer = _ReportSection(
      title: 'Cash Drawer Reconciliation',
      icon: Icons.point_of_sale_outlined,
      children: [
        _InfoRow(
          label: 'Closed sessions',
          value: '${report.closedDrawerCount}',
        ),
        _MoneyRow('Summed differences', report.drawerDifferenceCents),
      ],
    );

    final bestSellers = _ReportSection(
      title: 'Top 10 Best Sellers',
      icon: Icons.emoji_events_outlined,
      children: [
        if (report.bestSellers.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: Text('No paid order items for this period.'),
          )
        else
          for (var i = 0; i < report.bestSellers.length; i++)
            _BestSellerRow(rank: i + 1, item: report.bestSellers[i]),
      ],
    );

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 900) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              billing,
              const SizedBox(height: 12),
              payments,
              const SizedBox(height: 12),
              drawer,
              const SizedBox(height: 12),
              bestSellers,
            ],
          );
        }

        return Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                children: [billing, const SizedBox(height: 12), payments],
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                children: [drawer, const SizedBox(height: 12), bestSellers],
              ),
            ),
          ],
        );
      },
    );
  }
}

class _ReportSection extends StatelessWidget {
  const _ReportSection({
    required this.title,
    required this.icon,
    required this.children,
  });

  final String title;
  final IconData icon;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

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
                  width: 38,
                  height: 38,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    title,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ],
            ),
            const Divider(height: 22),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _MoneyRow extends StatelessWidget {
  const _MoneyRow(this.label, this.cents, {this.strong = false});

  final String label;
  final int cents;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(
          child: Text(
            label,
            style: strong ? const TextStyle(fontWeight: FontWeight.w800) : null,
          ),
        ),
        Text(
          formatMoney(cents),
          style: strong ? const TextStyle(fontWeight: FontWeight.w800) : null,
        ),
      ],
    ),
  );
}

class _InfoRow extends StatelessWidget {
  const _InfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 4),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class _BestSellerRow extends StatelessWidget {
  const _BestSellerRow({required this.rank, required this.item});

  final int rank;
  final BestSeller item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        children: [
          Container(
            width: 30,
            height: 30,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(9),
            ),
            child: Text(
              '$rank',
              style: const TextStyle(fontWeight: FontWeight.w800),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  '${item.quantity} sold',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            formatMoney(item.revenueCents),
            style: const TextStyle(fontWeight: FontWeight.w700),
          ),
        ],
      ),
    );
  }
}

class _ReportErrorCard extends StatelessWidget {
  const _ReportErrorCard({required this.error, required this.onRetry});

  final Object? error;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 42, color: scheme.error),
            const SizedBox(height: 12),
            Text(
              'Could not build the report',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 6),
            Text(
              '$error',
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 14),
            FilledButton.tonalIcon(
              onPressed: onRetry,
              icon: const Icon(Icons.refresh),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }
}

_ReportWindow _windowFor({
  required _ReportPreset preset,
  required DateTime customDay,
  required DateTime now,
}) {
  final today = DateTime(now.year, now.month, now.day);
  final currentMoment = now.isAfter(today)
      ? now
      : today.add(const Duration(microseconds: 1));

  switch (preset) {
    case _ReportPreset.today:
      return _ReportWindow(
        title: 'Daily Report',
        start: today,
        endExclusive: currentMoment,
        previousStart: today.subtract(const Duration(days: 1)),
        previousEndExclusive: currentMoment.subtract(const Duration(days: 1)),
        comparisonLabel: 'the same time yesterday',
      );

    case _ReportPreset.yesterday:
      final start = today.subtract(const Duration(days: 1));
      return _ReportWindow(
        title: 'Daily Report',
        start: start,
        endExclusive: today,
        previousStart: start.subtract(const Duration(days: 1)),
        previousEndExclusive: start,
        comparisonLabel: 'the previous day',
      );

    case _ReportPreset.thisWeek:
      final weekStart = today.subtract(Duration(days: today.weekday - 1));
      return _ReportWindow(
        title: 'This Week',
        start: weekStart,
        endExclusive: currentMoment,
        previousStart: weekStart.subtract(const Duration(days: 7)),
        previousEndExclusive: currentMoment.subtract(const Duration(days: 7)),
        comparisonLabel: 'the same point last week',
      );

    case _ReportPreset.recentWeeks:
      final start = currentMoment.subtract(const Duration(days: 28));
      return _ReportWindow(
        title: 'Recent 4 Weeks',
        start: start,
        endExclusive: currentMoment,
        previousStart: start.subtract(const Duration(days: 28)),
        previousEndExclusive: start,
        comparisonLabel: 'the previous 4 weeks',
      );

    case _ReportPreset.thisMonth:
      final monthStart = DateTime(today.year, today.month, 1);
      final previousMonthStart = DateTime(today.year, today.month - 1, 1);
      final elapsed = currentMoment.difference(monthStart);
      final previousMonthEnd = monthStart;
      final previousEndCandidate = previousMonthStart.add(elapsed);
      final previousEnd = previousEndCandidate.isAfter(previousMonthEnd)
          ? previousMonthEnd
          : previousEndCandidate;

      return _ReportWindow(
        title: 'This Month',
        start: monthStart,
        endExclusive: currentMoment,
        previousStart: previousMonthStart,
        previousEndExclusive: previousEnd,
        comparisonLabel: 'the same point last month',
      );

    case _ReportPreset.lastMonth:
      final monthStart = DateTime(today.year, today.month - 1, 1);
      final monthEnd = DateTime(today.year, today.month, 1);
      final previousMonthStart = DateTime(today.year, today.month - 2, 1);
      return _ReportWindow(
        title: 'Last Month',
        start: monthStart,
        endExclusive: monthEnd,
        previousStart: previousMonthStart,
        previousEndExclusive: monthStart,
        comparisonLabel: 'the month before',
      );

    case _ReportPreset.customDay:
      final start = DateTime(customDay.year, customDay.month, customDay.day);
      return _ReportWindow(
        title: 'Daily Report',
        start: start,
        endExclusive: start.add(const Duration(days: 1)),
        previousStart: start.subtract(const Duration(days: 1)),
        previousEndExclusive: start,
        comparisonLabel: 'the previous day',
      );
  }
}

String _formatDateRange(DateTime start, DateTime endExclusive) {
  final end = _isStartOfDay(endExclusive)
      ? endExclusive.subtract(const Duration(days: 1))
      : endExclusive;
  if (_sameDay(start, end)) {
    return DateFormat.yMMMMd().format(start);
  }

  if (start.year == end.year) {
    return '${DateFormat('MMM d').format(start)} – '
        '${DateFormat('MMM d, y').format(end)}';
  }

  return '${DateFormat.yMMMd().format(start)} – '
      '${DateFormat.yMMMd().format(end)}';
}

bool _sameDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

bool _isStartOfDay(DateTime value) =>
    value.hour == 0 &&
    value.minute == 0 &&
    value.second == 0 &&
    value.millisecond == 0 &&
    value.microsecond == 0;
