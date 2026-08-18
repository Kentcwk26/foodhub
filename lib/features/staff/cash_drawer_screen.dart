import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class CashDrawerScreen extends ConsumerWidget {
  const CashDrawerScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final drawer = ref.watch(openCashDrawerProvider);
    final staff = ref.watch(staffSessionProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Cash Drawer')),
      body: drawer.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (session) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(18),
                child: session == null
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Drawer closed',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'Non-zero cash payments require an open drawer session.',
                          ),
                          const SizedBox(height: 14),
                          FilledButton.icon(
                            onPressed: staff == null
                                ? null
                                : () => _open(context, ref),
                            icon: const Icon(Icons.lock_open),
                            label: const Text('Open Drawer'),
                          ),
                        ],
                      )
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Drawer open',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          Text(
                            'Opened by ${session.openedByStaffName} · Float ${formatMoney(session.openingFloatCents)}',
                          ),
                          const SizedBox(height: 12),
                          FutureBuilder<int>(
                            future: ref
                                .read(cashTransactionRepositoryProvider)
                                .expectedCashCents(session),
                            builder: (_, snap) => Text(
                              snap.hasData
                                  ? 'Expected cash: ${formatMoney(snap.data!)}'
                                  : 'Calculating expected cash…',
                              style: Theme.of(context).textTheme.titleLarge,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            children: [
                              OutlinedButton.icon(
                                onPressed: staff == null
                                    ? null
                                    : () => _adjust(context, ref, true),
                                icon: const Icon(Icons.add),
                                label: const Text('Cash In'),
                              ),
                              OutlinedButton.icon(
                                onPressed: staff == null
                                    ? null
                                    : () => _adjust(context, ref, false),
                                icon: const Icon(Icons.remove),
                                label: const Text('Cash Out'),
                              ),
                              FilledButton.icon(
                                onPressed: staff == null
                                    ? null
                                    : () => _close(context, ref),
                                icon: const Icon(Icons.lock),
                                label: const Text('Close & Reconcile'),
                              ),
                            ],
                          ),
                        ],
                      ),
              ),
            ),
            const SizedBox(height: 16),
            const Card(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: Text(
                  'Expected cash = opening float + completed cash sales + cash-in − cash-out. Closing stores counted cash and the reconciliation difference.',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _open(BuildContext context, WidgetRef ref) async {
    final text = await askText(
      context,
      title: 'Opening float',
      label: 'Amount (MYR)',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
    if (text == null || !context.mounted) return;
    final staff = ref.read(staffSessionProvider);
    if (staff == null) return;
    try {
      await ref
          .read(cashTransactionRepositoryProvider)
          .openDrawer(openingFloatCents: _cents(text), staff: staff);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _adjust(BuildContext context, WidgetRef ref, bool cashIn) async {
    final amount = await askText(
      context,
      title: cashIn ? 'Cash In' : 'Cash Out',
      label: 'Amount (MYR)',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
    if (amount == null || !context.mounted) return;
    final reason = await askText(
      context,
      title: 'Movement reason',
      label: 'Reason',
    );
    if (reason == null || !context.mounted) return;
    final staff = ref.read(staffSessionProvider);
    if (staff == null) return;
    try {
      await ref
          .read(cashTransactionRepositoryProvider)
          .addAdjustment(
            amountCents: _cents(amount),
            cashIn: cashIn,
            reason: reason,
            staff: staff,
          );
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _close(BuildContext context, WidgetRef ref) async {
    final text = await askText(
      context,
      title: 'Close drawer',
      label: 'Physically counted cash (MYR)',
      keyboardType: const TextInputType.numberWithOptions(decimal: true),
    );
    if (text == null || !context.mounted) return;
    final staff = ref.read(staffSessionProvider);
    if (staff == null) return;
    try {
      await ref
          .read(cashTransactionRepositoryProvider)
          .closeDrawer(countedCashCents: _cents(text), staff: staff);
    } catch (e) {
      await showError(context, e);
    }
  }

  int _cents(String text) =>
      ((double.tryParse(text.trim()) ?? -1) * 100).round();
}
