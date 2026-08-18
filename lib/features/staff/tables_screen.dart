import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class TablesScreen extends ConsumerWidget {
  const TablesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tables = ref.watch(tablesProvider);
    final canSeed = tables.hasValue && (tables.value?.isEmpty ?? false);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Tables'),
        actions: [
          if (canSeed)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: context.isCompact
                  ? IconButton(
                      tooltip: 'Seed 12 tables',
                      onPressed: () => _seed(context, ref),
                      icon: const Icon(Icons.auto_awesome),
                    )
                  : TextButton.icon(
                      onPressed: () => _seed(context, ref),
                      icon: const Icon(Icons.auto_awesome),
                      label: const Text('Seed 12 tables'),
                    ),
            ),
        ],
      ),
      body: tables.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => _TableError(message: 'Could not load tables: $e'),
        data: (items) {
          if (items.isEmpty) {
            return _EmptyTables(onSeed: () => _seed(context, ref));
          }

          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: AdaptivePage(
                  padding: context.pagePadding.copyWith(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Restaurant floor',
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Live seating, table state and customer QR ordering sessions.',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: EdgeInsets.fromLTRB(
                  context.isCompact ? 16 : 24,
                  0,
                  context.isCompact ? 16 : 24,
                  context.isCompact ? 24 : 32,
                ),
                sliver: SliverLayoutBuilder(
                  builder: (context, constraints) {
                    final width = constraints.crossAxisExtent;
                    final columns = width >= 1120
                        ? 4
                        : width >= 760
                        ? 3
                        : width >= 500
                        ? 2
                        : 1;
                    return SliverGrid(
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        mainAxisSpacing: 12,
                        crossAxisSpacing: 12,
                        childAspectRatio: columns == 1 ? 2.35 : 1.55,
                      ),
                      delegate: SliverChildBuilderDelegate(
                        (context, index) => _TableCard(items[index]),
                        childCount: items.length,
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _seed(BuildContext context, WidgetRef ref) async {
    try {
      await ref.read(tableQrRepositoryProvider).seedStandardTablesIfEmpty();
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }
}

class _TableCard extends StatelessWidget {
  const _TableCard(this.table);
  final RestaurantTable table;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final icon = switch (table.status) {
      TableStatus.available => Icons.event_seat_outlined,
      TableStatus.occupied => Icons.groups_2_outlined,
      TableStatus.paymentPending => Icons.payments_outlined,
    };

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => context.go('/tables/${table.id}'),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(icon, color: scheme.onPrimaryContainer),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Table ${table.number}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        Text(
                          '${table.capacity} seats',
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              const Spacer(),
              Row(
                children: [
                  StatusChip(prettyEnum(table.status)),
                  const Spacer(),
                  if (table.qrActive)
                    Tooltip(
                      message: 'QR ordering active',
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: scheme.tertiaryContainer,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.qr_code_2,
                              size: 17,
                              color: scheme.onTertiaryContainer,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              'QR',
                              style: TextStyle(
                                color: scheme.onTertiaryContainer,
                              ),
                            ),
                          ],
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

class _EmptyTables extends StatelessWidget {
  const _EmptyTables({required this.onSeed});
  final VoidCallback onSeed;

  @override
  Widget build(BuildContext context) {
    return AdaptivePage(
      maxWidth: 620,
      alignment: Alignment.center,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.table_restaurant_outlined,
                size: 48,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 16),
              Text(
                'No tables configured',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Initialize the demo floor with 12 standard restaurant tables.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: onSeed,
                icon: const Icon(Icons.auto_awesome),
                label: const Text('Seed 12 tables'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TableError extends StatelessWidget {
  const _TableError({required this.message});
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(message, textAlign: TextAlign.center),
    ),
  );
}
