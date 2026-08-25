import 'package:cloud_firestore/cloud_firestore.dart';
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
        data: (session) => LayoutBuilder(
          builder: (context, constraints) {
            final horizontalPadding = constraints.maxWidth < 600 ? 12.0 : 18.0;

            return SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                horizontalPadding,
                16,
                horizontalPadding,
                28,
              ),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  minHeight: constraints.maxHeight - 44,
                ),
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 960),
                    child: session == null
                        ? _ClosedDrawerCard(
                            canOpen: staff != null,
                            onOpen: () => _open(context, ref),
                          )
                        : _OpenDrawerCard(
                            sessionId: session.id,
                            openedBy: session.openedByStaffName,
                            openingFloatCents: session.openingFloatCents,
                            canAct: staff != null,
                            expectedFuture: ref
                                .read(cashTransactionRepositoryProvider)
                                .expectedCashCents(session),
                            onCashIn: () => _adjust(context, ref, true),
                            onCashOut: () => _adjust(context, ref, false),
                            onClose: () => _close(context, ref),
                          ),
                  ),
                ),
              ),
            );
          },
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
      label: cashIn
          ? 'Reason (additional float, returned cash, correction…)'
          : 'Reason (bank deposit, safe transfer, petty cash…)',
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

class _ClosedDrawerCard extends StatelessWidget {
  const _ClosedDrawerCard({required this.canOpen, required this.onOpen});

  final bool canOpen;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        children: [
          Container(
            width: 76,
            height: 76,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(24),
            ),
            child: Icon(
              Icons.lock_outline,
              size: 38,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Drawer Closed',
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 7),
          Text(
            'Open a drawer session before accepting non-zero cash payments.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: canOpen ? onOpen : null,
            icon: const Icon(Icons.lock_open),
            label: const Text('Open Drawer'),
          ),
        ],
      ),
    );
  }
}

class _OpenDrawerCard extends StatelessWidget {
  const _OpenDrawerCard({
    required this.sessionId,
    required this.openedBy,
    required this.openingFloatCents,
    required this.canAct,
    required this.expectedFuture,
    required this.onCashIn,
    required this.onCashOut,
    required this.onClose,
  });

  final String sessionId;
  final String openedBy;
  final int openingFloatCents;
  final bool canAct;
  final Future<int> expectedFuture;
  final VoidCallback onCashIn;
  final VoidCallback onCashOut;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(
                  Icons.point_of_sale_outlined,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Drawer Open',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Opened by $openedBy',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.surface.withValues(alpha: 0.74),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Text(
                  'ACTIVE',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final compact = constraints.maxWidth < 640;

              final opening = _DrawerMetric(
                label: 'Opening float',
                value: formatMoney(openingFloatCents),
                icon: Icons.savings_outlined,
              );

              final expected = FutureBuilder<int>(
                future: expectedFuture,
                builder: (_, snap) => _DrawerMetric(
                  label: 'Expected cash',
                  value: snap.hasData
                      ? formatMoney(snap.data!)
                      : 'Calculating…',
                  icon: Icons.account_balance_wallet_outlined,
                ),
              );

              if (compact) {
                return Column(
                  children: [opening, const SizedBox(height: 10), expected],
                );
              }

              return Row(
                children: [
                  Expanded(child: opening),
                  const SizedBox(width: 10),
                  Expanded(child: expected),
                ],
              );
            },
          ),
          const SizedBox(height: 18),
          Row(
            children: [
              OutlinedButton.icon(
                onPressed: canAct ? onCashIn : null,
                icon: const Icon(Icons.add),
                label: const Text('Cash In'),
              ),
              const SizedBox(width: 9),
              OutlinedButton.icon(
                onPressed: canAct ? onCashOut : null,
                icon: const Icon(Icons.remove),
                label: const Text('Cash Out'),
              ),
              const Spacer(),
              FilledButton.icon(
                onPressed: canAct ? onClose : null,
                icon: const Icon(Icons.lock),
                label: const Text('Close & Reconcile'),
              ),
            ],
          ),
          const SizedBox(height: 18),
          _CashMovementDetails(sessionId: sessionId),
        ],
      ),
    );
  }
}

class _CashMovementDetails extends ConsumerWidget {
  const _CashMovementDetails({required this.sessionId});

  final String sessionId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final db = ref.watch(firestoreProvider);
    final scheme = Theme.of(context).colorScheme;

    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: db
          .collection('cashDrawerAdjustments')
          .where('cashDrawerSessionId', isEqualTo: sessionId)
          .snapshots(),
      builder: (context, snapshot) {
        if (snapshot.hasError) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Text(
              'Cash movement details could not be loaded.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          );
        }

        if (!snapshot.hasData) {
          return Container(
            padding: const EdgeInsets.symmetric(vertical: 18),
            alignment: Alignment.center,
            child: const CircularProgressIndicator(strokeWidth: 2),
          );
        }

        final docs = snapshot.data!.docs.toList()
          ..sort((a, b) {
            final aTime =
                (a.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime(0);
            final bTime =
                (b.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime(0);
            return bTime.compareTo(aTime);
          });

        if (docs.isEmpty) {
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: scheme.surface.withValues(alpha: 0.78),
              borderRadius: BorderRadius.circular(15),
            ),
            child: Row(
              children: [
                Icon(Icons.swap_vert, color: scheme.onSurfaceVariant),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'No Cash In / Cash Out movements for this drawer yet.',
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],
            ),
          );
        }

        var cashInTotal = 0;
        var cashOutTotal = 0;

        for (final doc in docs) {
          final data = doc.data();
          final amount = (data['amountCents'] as num?)?.round() ?? 0;
          if (data['type'] == 'cashIn') {
            cashInTotal += amount;
          } else if (data['type'] == 'cashOut') {
            cashOutTotal += amount;
          }
        }

        return Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: scheme.surface.withValues(alpha: 0.78),
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(Icons.swap_vert, color: scheme.primary),
                  const SizedBox(width: 9),
                  Expanded(
                    child: Text(
                      'Cash Movements',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  Text(
                    '${docs.length} movement${docs.length == 1 ? '' : 's'}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: _MovementSummary(
                      label: 'Cash In',
                      value: formatMoney(cashInTotal),
                      icon: Icons.add_circle_outline,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _MovementSummary(
                      label: 'Cash Out',
                      value: formatMoney(cashOutTotal),
                      icon: Icons.remove_circle_outline,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              for (var i = 0; i < docs.length; i++) ...[
                _CashMovementRow(data: docs[i].data()),
                if (i != docs.length - 1) const Divider(height: 1),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _MovementSummary extends StatelessWidget {
  const _MovementSummary({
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
      padding: const EdgeInsets.all(11),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 20, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CashMovementRow extends StatelessWidget {
  const _CashMovementRow({required this.data});

  final Map<String, dynamic> data;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final cashIn = data['type'] == 'cashIn';
    final amount = (data['amountCents'] as num?)?.round() ?? 0;
    final reason = (data['reason'] as String? ?? '').trim();
    final staffName = (data['staffName'] as String? ?? '').trim();
    final source = (data['source'] as String? ?? 'manual').trim();
    final createdAt = (data['createdAt'] as Timestamp?)?.toDate();

    final dateText = createdAt == null
        ? 'Time unavailable'
        : '${MaterialLocalizations.of(context).formatMediumDate(createdAt)} · '
              '${TimeOfDay.fromDateTime(createdAt).format(context)}';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 11),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: cashIn ? scheme.primaryContainer : scheme.errorContainer,
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(
              cashIn ? Icons.add : Icons.remove,
              size: 20,
              color: cashIn
                  ? scheme.onPrimaryContainer
                  : scheme.onErrorContainer,
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Text(
                            cashIn ? 'Cash In' : 'Cash Out',
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                          if (source == 'expense') ...[
                            const SizedBox(width: 7),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Expense',
                                style: Theme.of(context).textTheme.labelSmall
                                    ?.copyWith(
                                      color: scheme.onSecondaryContainer,
                                      fontWeight: FontWeight.w700,
                                    ),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                    Text(
                      '${cashIn ? '+' : '−'}${formatMoney(amount)}',
                      style: TextStyle(
                        color: cashIn ? scheme.primary : scheme.error,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
                if (reason.isNotEmpty) ...[
                  const SizedBox(height: 3),
                  Text(reason),
                ],
                const SizedBox(height: 4),
                Text(
                  [if (staffName.isNotEmpty) staffName, dateText].join(' · '),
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

class _DrawerMetric extends StatelessWidget {
  const _DrawerMetric({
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(15),
      ),
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20),
          ),
          const SizedBox(width: 11),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: Theme.of(
                    context,
                  ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
