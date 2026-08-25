import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';

class MyOrdersScreen extends ConsumerWidget {
  const MyOrdersScreen({super.key, required this.token});
  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('My Orders'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: context.isCompact
                ? IconButton(
                    tooltip: 'Order more food',
                    onPressed: () => context.go('/q/$token'),
                    icon: const Icon(Icons.restaurant_menu),
                  )
                : TextButton.icon(
                    onPressed: () => context.go('/q/$token'),
                    icon: const Icon(Icons.restaurant_menu),
                    label: const Text('Order More'),
                  ),
          ),
        ],
      ),
      body: FutureBuilder(
        future: ref.read(orderRepositoryProvider).ensureCustomerSession(),
        builder: (context, userSnap) {
          if (userSnap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }

          if (userSnap.hasError || userSnap.data == null) {
            return Center(
              child: AdaptivePage(
                maxWidth: 620,
                child: _OrdersMessageCard(
                  icon: Icons.person_off_outlined,
                  title: 'Customer session unavailable',
                  message: 'Customer session error: ${userSnap.error}',
                ),
              ),
            );
          }

          return StreamBuilder<List<FoodOrder>>(
            stream: ref
                .read(orderRepositoryProvider)
                .watchCustomerOrders(
                  customerUid: userSnap.data!.uid,
                  qrToken: token,
                ),
            builder: (context, snap) {
              if (!snap.hasData) {
                return const Center(child: CircularProgressIndicator());
              }

              final orders = snap.data!;
              if (orders.isEmpty) {
                return _EmptyOrders(token: token);
              }

              return AdaptiveScrollPage(
                maxWidth: 1200,
                children: [
                  _OrdersHero(orderCount: orders.length),
                  const SizedBox(height: 18),
                  LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 800 ? 2 : 1;
                      const spacing = 12.0;
                      final cardWidth =
                          (constraints.maxWidth - ((columns - 1) * spacing)) /
                          columns;

                      return Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final order in orders)
                            SizedBox(
                              width: cardWidth,
                              child: _OrderCard(token: token, order: order),
                            ),
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _OrdersHero extends StatelessWidget {
  const _OrdersHero({required this.orderCount});

  final int orderCount;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: EdgeInsets.all(context.isCompact ? 16 : 20),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.receipt_long_outlined, color: scheme.onPrimary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Your orders',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$orderCount dine-in / takeaway order${orderCount == 1 ? '' : 's'} from this QR session',
                  style: TextStyle(color: scheme.onPrimaryContainer),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _OrderCard extends ConsumerWidget {
  const _OrderCard({required this.token, required this.order});
  final String token;
  final FoodOrder order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final items = ref.watch(orderItemsProvider(order.id));
    final status = order.effectiveStatus();
    final scheme = Theme.of(context).colorScheme;
    final shortId = order.id.length <= 8 ? order.id : order.id.substring(0, 8);

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: InkWell(
        onTap: () => context.go('/q/$token/orders/${order.id}'),
        child: Padding(
          padding: EdgeInsets.all(context.isCompact ? 15 : 18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: _statusColor(context, status),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Icon(_icon(status), color: scheme.onSurface),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Order $shortId',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: 3),
                        Row(
                          children: [
                            Icon(
                              order.source == OrderSource.takeaway
                                  ? Icons.takeout_dining_outlined
                                  : Icons.table_restaurant_outlined,
                              size: 15,
                              color: scheme.onSurfaceVariant,
                            ),
                            const SizedBox(width: 5),
                            Expanded(
                              child: Text(
                                order.source == OrderSource.takeaway
                                    ? 'Takeaway #${(order.takeawayNumber ?? 0).toString().padLeft(5, '0')}'
                                    : 'Dine-in · Table ${order.tableNumber ?? '-'}',
                                style: Theme.of(context).textTheme.bodySmall
                                    ?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                              ),
                            ),
                          ],
                        ),
                        if (order.createdAt != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            TimeOfDay.fromDateTime(
                              order.createdAt!,
                            ).format(context),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  _StatusPill(
                    label: _label(status),
                    color: _statusColor(context, status),
                  ),
                ],
              ),
              const Divider(height: 22),
              items.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('$e'),
                data: (values) {
                  if (values.isEmpty) {
                    return Text(
                      'No items found.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    );
                  }

                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final value in values.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: 9),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              SizedBox(
                                width: 32,
                                child: Text(
                                  '${value.quantity}×',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      value.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                    if (value.modifiers.isNotEmpty ||
                                        value.options.isNotEmpty) ...[
                                      const SizedBox(height: 3),
                                      Text(
                                        [
                                          ...value.modifiers.map(
                                            (modifier) => modifier.name,
                                          ),
                                          ...value.options.map(
                                            (option) => option.name,
                                          ),
                                        ].join(' • '),
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context)
                                            .textTheme
                                            .bodySmall
                                            ?.copyWith(
                                              color: scheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      if (values.length > 3)
                        Text(
                          '+${values.length - 3} more item${values.length - 3 == 1 ? '' : 's'}',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Row(
                  children: [
                    Icon(_icon(status), size: 17),
                    const SizedBox(width: 7),
                    Expanded(
                      child: Text(
                        _guidance(status),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                    const Icon(Icons.chevron_right, size: 20),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Color _statusColor(BuildContext context, OrderStatus status) {
    final scheme = Theme.of(context).colorScheme;
    return switch (status) {
      OrderStatus.reviewing => scheme.tertiaryContainer,
      OrderStatus.confirmed => scheme.secondaryContainer,
      OrderStatus.ready => scheme.primaryContainer,
      OrderStatus.served => scheme.primaryContainer,
      OrderStatus.paid => scheme.primaryContainer,
      OrderStatus.voided => scheme.errorContainer,
    };
  }

  String _label(OrderStatus s) => switch (s) {
    OrderStatus.reviewing => 'Reviewing',
    OrderStatus.confirmed => 'Preparing',
    OrderStatus.ready => 'Ready',
    OrderStatus.served => 'Served',
    OrderStatus.paid => 'Paid',
    OrderStatus.voided => 'Cancelled',
  };

  String _guidance(OrderStatus s) => switch (s) {
    OrderStatus.reviewing => 'Changes are still available',
    OrderStatus.confirmed => 'Kitchen is preparing this order',
    OrderStatus.ready => 'Your order is ready',
    OrderStatus.served => 'Order served',
    OrderStatus.paid => 'Payment completed',
    OrderStatus.voided => 'Order cancelled',
  };

  IconData _icon(OrderStatus s) => switch (s) {
    OrderStatus.reviewing => Icons.edit_note,
    OrderStatus.confirmed => Icons.soup_kitchen_outlined,
    OrderStatus.ready => Icons.notifications_active_outlined,
    OrderStatus.served => Icons.room_service_outlined,
    OrderStatus.paid => Icons.check_circle_outline,
    OrderStatus.voided => Icons.cancel_outlined,
  };
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.label, required this.color});
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(
      label,
      style: Theme.of(
        context,
      ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _OrdersMessageCard extends StatelessWidget {
  const _OrdersMessageCard({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 50, color: Theme.of(context).colorScheme.primary),
          const SizedBox(height: 14),
          Text(title, style: Theme.of(context).textTheme.headlineSmall),
          const SizedBox(height: 8),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _EmptyOrders extends StatelessWidget {
  const _EmptyOrders({required this.token});
  final String token;

  @override
  Widget build(BuildContext context) => Center(
    child: AdaptivePage(
      maxWidth: 540,
      child: Card(
        child: Padding(
          padding: const EdgeInsets.all(30),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: Theme.of(context).colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Icon(
                  Icons.receipt_long_outlined,
                  size: 36,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'No orders yet',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Orders placed from this QR session will appear here.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => context.go('/q/$token'),
                icon: const Icon(Icons.restaurant_menu),
                label: const Text('Order Food'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
