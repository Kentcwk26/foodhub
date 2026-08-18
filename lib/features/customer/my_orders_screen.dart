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
        future: ref.read(orderRepositoryProvider).ensureAnonymousCustomer(),
        builder: (context, userSnap) {
          if (userSnap.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (userSnap.hasError || userSnap.data == null) {
            return Center(
              child: AdaptivePage(
                maxWidth: 620,
                child: Text(
                  'Guest session error: ${userSnap.error}',
                  textAlign: TextAlign.center,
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
                maxWidth: 880,
                children: [
                  Text(
                    'Your table orders',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Open an order to review its live status and available actions.',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (final order in orders) ...[
                    _OrderCard(token: token, order: order),
                    const SizedBox(height: 10),
                  ],
                ],
              );
            },
          );
        },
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
      child: InkWell(
        onTap: () => context.go('/q/$token/orders/${order.id}'),
        child: Padding(
          padding: EdgeInsets.all(context.isCompact ? 14 : 18),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: _statusColor(context, status),
                  borderRadius: BorderRadius.circular(15),
                ),
                child: Icon(_icon(status), color: scheme.onSurface),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Order $shortId',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ),
                        _StatusPill(label: _label(status)),
                      ],
                    ),
                    const SizedBox(height: 6),
                    items.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text('$e'),
                      data: (values) => Text(
                        values
                            .map((i) => '${i.quantity}× ${i.name}')
                            .join(' • '),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Text(
                          _guidance(status),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                        const Spacer(),
                        const Icon(Icons.chevron_right, size: 20),
                      ],
                    ),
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
  const _StatusPill({required this.label});
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(10),
    ),
    child: Text(label, style: Theme.of(context).textTheme.labelMedium),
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
          padding: const EdgeInsets.all(28),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 50,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 14),
              Text(
                'No orders yet',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Orders placed from this QR session will appear here.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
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
