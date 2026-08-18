import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class KitchenScreen extends ConsumerWidget {
  const KitchenScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final orders = ref.watch(kitchenOrdersProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Kitchen')),
      body: orders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => items.isEmpty
            ? const Center(child: Text('Kitchen queue is clear.'))
            : LayoutBuilder(
                builder: (context, c) {
                  final columns = c.maxWidth >= 1100
                      ? 3
                      : c.maxWidth >= 700
                      ? 2
                      : 1;
                  return GridView.builder(
                    padding: const EdgeInsets.all(16),
                    gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                      crossAxisCount: columns,
                      mainAxisSpacing: 12,
                      crossAxisSpacing: 12,
                      childAspectRatio: columns == 1 ? 1.65 : 1.05,
                    ),
                    itemCount: items.length,
                    itemBuilder: (_, i) => _KitchenOrderCard(items[i]),
                  );
                },
              ),
      ),
    );
  }
}

class _KitchenOrderCard extends ConsumerWidget {
  const _KitchenOrderCard(this.order);
  final FoodOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(orderItemsProvider(order.id));
    final effective = order.effectiveStatus();
    final location = order.source == OrderSource.takeaway
        ? 'Takeaway #${order.takeawayNumber ?? '-'}'
        : 'Table ${order.tableNumber ?? '-'}';
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    location,
                    style: Theme.of(context).textTheme.titleLarge,
                  ),
                ),
                StatusChip(prettyEnum(effective)),
              ],
            ),
            Text('Order ${_shortId(order.id)} · ${prettyEnum(order.source)}'),
            if (order.isReviewOpen())
              Text(
                'Customer review open until ${TimeOfDay.fromDateTime(order.reviewEndsAt!).format(context)}',
              ),
            const Divider(),
            Expanded(
              child: items.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (e, _) => Text('$e'),
                data: (lines) => ListView(
                  children: [
                    for (final item in lines)
                      ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text('${item.quantity}× ${item.name}'),
                        subtitle: Text(
                          [
                            if (item.modifiers.isNotEmpty)
                              item.modifiers.map((m) => m.name).join(', '),
                            if (item.notes.isNotEmpty) 'Note: ${item.notes}',
                          ].join('\n'),
                        ),
                        trailing: item.served
                            ? const Icon(Icons.check_circle)
                            : IconButton(
                                tooltip: 'Mark item served',
                                onPressed:
                                    effective == OrderStatus.confirmed ||
                                        effective == OrderStatus.ready
                                    ? () => _run(
                                        context,
                                        () => ref
                                            .read(orderRepositoryProvider)
                                            .markItemServed(order.id, item.id),
                                      )
                                    : null,
                                icon: const Icon(Icons.room_service_outlined),
                              ),
                      ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              children: [
                if (effective == OrderStatus.confirmed)
                  OutlinedButton.icon(
                    onPressed: order.isReviewOpen()
                        ? null
                        : () => _run(
                            context,
                            () => ref
                                .read(orderRepositoryProvider)
                                .markReady(order.id),
                          ),
                    icon: const Icon(Icons.done_all),
                    label: const Text('Ready'),
                  ),
                if (effective == OrderStatus.ready &&
                    order.source != OrderSource.takeaway)
                  FilledButton.icon(
                    onPressed: () => _run(
                      context,
                      () => ref
                          .read(orderRepositoryProvider)
                          .markWholeOrderServed(order.id),
                    ),
                    icon: const Icon(Icons.room_service),
                    label: const Text('Serve all'),
                  ),
                if (effective == OrderStatus.ready &&
                    order.source == OrderSource.takeaway)
                  FilledButton.icon(
                    onPressed: () => _run(
                      context,
                      () => ref
                          .read(orderRepositoryProvider)
                          .collectTakeaway(order.id),
                    ),
                    icon: const Icon(Icons.shopping_bag_outlined),
                    label: const Text('Collected'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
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

  String _shortId(String id) => id.length <= 8 ? id : id.substring(0, 8);
}
