import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/layout/adaptive_layout.dart';
import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';

class OrderReviewScreen extends ConsumerStatefulWidget {
  const OrderReviewScreen({
    super.key,
    required this.token,
    required this.orderId,
  });

  final String token;
  final String orderId;

  @override
  ConsumerState<OrderReviewScreen> createState() => _OrderReviewScreenState();
}

class _OrderReviewScreenState extends ConsumerState<OrderReviewScreen> {
  Timer? timer;

  @override
  void initState() {
    super.initState();
    timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(orderProvider(widget.orderId));
    final itemsAsync = ref.watch(orderItemsProvider(widget.orderId));

    return Scaffold(
      appBar: AppBar(title: const Text('Order Status')),
      body: orderAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (order) {
          if (order == null) {
            return const Center(child: Text('Order not found.'));
          }

          if (order.qrToken != widget.token) {
            return const Center(
              child: Text('This order does not belong to this QR session.'),
            );
          }

          final status = order.effectiveStatus();
          final reviewOpen = order.isReviewOpen();
          final remaining = reviewOpen
              ? order.reviewEndsAt!.difference(DateTime.now())
              : Duration.zero;
          final shortId = order.id.length <= 8
              ? order.id
              : order.id.substring(0, 8);

          Widget buildItemsPanel() {
            return Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: EdgeInsets.all(context.isCompact ? 15 : 18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Order Items',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 12),
                    itemsAsync.when(
                      loading: () => const LinearProgressIndicator(),
                      error: (e, _) => Text('$e'),
                      data: (items) {
                        if (items.isEmpty) {
                          return const Padding(
                            padding: EdgeInsets.symmetric(vertical: 20),
                            child: Text(
                              'No items found in this order.',
                              textAlign: TextAlign.center,
                            ),
                          );
                        }

                        final subtotal = items.fold<int>(
                          0,
                          (sum, item) => sum + item.lineTotalCents,
                        );

                        return Column(
                          children: [
                            for (var i = 0; i < items.length; i++) ...[
                              _ReviewItemRow(
                                item: items[i],
                                reviewOpen: reviewOpen,
                                onEdit: () => _editItem(context, items[i]),
                              ),
                              if (i != items.length - 1)
                                const Divider(height: 22),
                            ],
                            const Divider(height: 26),
                            Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Subtotal',
                                    style: Theme.of(
                                      context,
                                    ).textTheme.titleMedium,
                                  ),
                                ),
                                Text(
                                  formatMoney(subtotal),
                                  style: Theme.of(context).textTheme.titleLarge
                                      ?.copyWith(
                                        color: Theme.of(
                                          context,
                                        ).colorScheme.primary,
                                        fontWeight: FontWeight.w800,
                                      ),
                                ),
                              ],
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

          final statusPanel = _OrderStatusCard(
            shortId: shortId,
            status: status,
            reviewOpen: reviewOpen,
            remaining: remaining,
            fulfilmentLabel: order.source == OrderSource.takeaway
                ? 'Takeaway #${(order.takeawayNumber ?? 0).toString().padLeft(5, '0')}'
                : 'Dine-in · Table ${order.tableNumber ?? '-'}',
            fulfilmentIcon: order.source == OrderSource.takeaway
                ? Icons.takeout_dining_outlined
                : Icons.table_restaurant_outlined,
          );

          final actionsPanel = _OrderActionsCard(
            reviewOpen: reviewOpen,
            onConfirm: () => _confirm(context),
            onCancel: () => _cancel(context),
            onOrderMore: () => context.go('/q/${widget.token}'),
            onMyOrders: () => context.go('/q/${widget.token}/orders'),
          );

          return AdaptiveScrollPage(
            maxWidth: 1120,
            children: [
              LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 900;

                  if (!wide) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        statusPanel,
                        const SizedBox(height: 12),
                        buildItemsPanel(),
                        const SizedBox(height: 12),
                        actionsPanel,
                      ],
                    );
                  }

                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: buildItemsPanel()),
                      const SizedBox(width: 16),
                      SizedBox(
                        width: 350,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            statusPanel,
                            const SizedBox(height: 12),
                            actionsPanel,
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 24),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editItem(BuildContext context, OrderItem item) async {
    final q = TextEditingController(text: '${item.quantity}');
    final note = TextEditingController(text: item.notes);

    final result = await showDialog<(int, String)>(
      context: context,
      builder: (_) => AlertDialog(
        title: Text('Edit ${item.name}'),
        content: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextField(
                controller: q,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: 'Quantity (1–${AppConstants.maxCustomerQuantity})',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: note,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Special request'),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, (
              int.tryParse(q.text) ?? 0,
              note.text.trim(),
            )),
            child: const Text('Save'),
          ),
        ],
      ),
    );

    q.dispose();
    note.dispose();

    if (result == null || !context.mounted) return;

    try {
      await ref
          .read(orderRepositoryProvider)
          .editCustomerItem(
            orderId: widget.orderId,
            itemId: item.id,
            quantity: result.$1,
            notes: result.$2,
          );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _cancel(BuildContext context) async {
    try {
      await ref
          .read(orderRepositoryProvider)
          .cancelCustomerOrder(widget.orderId);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }

  Future<void> _confirm(BuildContext context) async {
    try {
      await ref
          .read(orderRepositoryProvider)
          .confirmCustomerOrder(widget.orderId);
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}

class _OrderStatusCard extends StatelessWidget {
  const _OrderStatusCard({
    required this.shortId,
    required this.status,
    required this.reviewOpen,
    required this.remaining,
    required this.fulfilmentLabel,
    required this.fulfilmentIcon,
  });

  final String shortId;
  final OrderStatus status;
  final bool reviewOpen;
  final Duration remaining;
  final String fulfilmentLabel;
  final IconData fulfilmentIcon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = _statusColor(context, status);
    final progress = _statusProgress(status);

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(context.isCompact ? 16 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 48,
                  height: 48,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(15),
                  ),
                  child: Icon(_statusIcon(status), size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _statusTitle(status),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Order $shortId',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Row(
                        children: [
                          Icon(
                            fulfilmentIcon,
                            size: 15,
                            color: scheme.onSurfaceVariant,
                          ),
                          const SizedBox(width: 5),
                          Expanded(
                            child: Text(
                              fulfilmentLabel,
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    color: scheme.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Text(
              _statusMessage(status, reviewOpen),
              style: const TextStyle(height: 1.4),
            ),
            if (status != OrderStatus.voided) ...[
              const SizedBox(height: 16),
              LinearProgressIndicator(
                value: progress,
                minHeight: 7,
                borderRadius: BorderRadius.circular(999),
              ),
              const SizedBox(height: 7),
              Row(
                children: [
                  Text('Placed', style: Theme.of(context).textTheme.bodySmall),
                  const Spacer(),
                  Text('Paid', style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ],
            if (reviewOpen) ...[
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(11),
                decoration: BoxDecoration(
                  color: scheme.tertiaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.timer_outlined,
                      size: 20,
                      color: scheme.onTertiaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Review time remaining',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onTertiaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${remaining.inMinutes}:'
                      '${(remaining.inSeconds % 60).toString().padLeft(2, '0')}',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        color: scheme.onTertiaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ReviewItemRow extends StatelessWidget {
  const _ReviewItemRow({
    required this.item,
    required this.reviewOpen,
    required this.onEdit,
  });

  final OrderItem item;
  final bool reviewOpen;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: 40,
          height: 40,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: scheme.secondaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            '${item.quantity}×',
            style: const TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
        const SizedBox(width: 11),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: Theme.of(
                  context,
                ).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w800),
              ),
              if (item.modifiers.isNotEmpty || item.options.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final modifier in item.modifiers)
                      _ReviewSelectionChip(
                        icon: Icons.radio_button_checked,
                        label: modifier.name,
                      ),
                    for (final option in item.options)
                      _ReviewSelectionChip(
                        icon: Icons.check_box_outlined,
                        label: option.name,
                      ),
                  ],
                ),
              ],
              if (item.notes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Note: ${item.notes}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ),
              ],
              if (reviewOpen) ...[
                const SizedBox(height: 6),
                TextButton.icon(
                  onPressed: onEdit,
                  style: TextButton.styleFrom(
                    padding: EdgeInsets.zero,
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 17),
                  label: const Text('Edit item'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: 8),
        Text(
          formatMoney(item.lineTotalCents),
          style: const TextStyle(fontWeight: FontWeight.w800),
        ),
      ],
    );
  }
}

class _ReviewSelectionChip extends StatelessWidget {
  const _ReviewSelectionChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(9),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: scheme.onSurfaceVariant),
          const SizedBox(width: 5),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _OrderActionsCard extends StatelessWidget {
  const _OrderActionsCard({
    required this.reviewOpen,
    required this.onConfirm,
    required this.onCancel,
    required this.onOrderMore,
    required this.onMyOrders,
  });

  final bool reviewOpen;
  final VoidCallback onConfirm;
  final VoidCallback onCancel;
  final VoidCallback onOrderMore;
  final VoidCallback onMyOrders;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(context.isCompact ? 16 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Actions',
              style: Theme.of(
                context,
              ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 12),
            if (reviewOpen) ...[
              FilledButton.icon(
                onPressed: onConfirm,
                icon: const Icon(Icons.check),
                label: const Text('Confirm Early'),
              ),
              const SizedBox(height: 8),
              OutlinedButton.icon(
                onPressed: onCancel,
                icon: const Icon(Icons.cancel_outlined),
                label: const Text('Cancel Order'),
                style: OutlinedButton.styleFrom(foregroundColor: scheme.error),
              ),
              const Divider(height: 26),
            ],
            FilledButton.tonalIcon(
              onPressed: onOrderMore,
              icon: const Icon(Icons.restaurant_menu),
              label: const Text('Order More Food'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onMyOrders,
              icon: const Icon(Icons.receipt_long_outlined),
              label: const Text('My Orders'),
            ),
          ],
        ),
      ),
    );
  }
}

String _statusTitle(OrderStatus status) => switch (status) {
  OrderStatus.reviewing => 'Reviewing',
  OrderStatus.confirmed => 'Preparing',
  OrderStatus.ready => 'Ready',
  OrderStatus.served => 'Served',
  OrderStatus.paid => 'Paid',
  OrderStatus.voided => 'Cancelled',
};

String _statusMessage(OrderStatus status, bool reviewOpen) => switch (status) {
  OrderStatus.reviewing when reviewOpen =>
    'You can still edit quantities or notes, cancel the order, or confirm it early during the five-minute review window.',
  OrderStatus.reviewing =>
    'The review window has ended and the kitchen can proceed.',
  OrderStatus.confirmed => 'The kitchen is preparing your order.',
  OrderStatus.ready => 'Your order is ready for service.',
  OrderStatus.served => 'Your order has been served.',
  OrderStatus.paid => 'This order has been paid.',
  OrderStatus.voided => 'This order was cancelled during the review window.',
};

IconData _statusIcon(OrderStatus status) => switch (status) {
  OrderStatus.reviewing => Icons.edit_note,
  OrderStatus.confirmed => Icons.soup_kitchen_outlined,
  OrderStatus.ready => Icons.notifications_active_outlined,
  OrderStatus.served => Icons.room_service_outlined,
  OrderStatus.paid => Icons.check_circle_outline,
  OrderStatus.voided => Icons.cancel_outlined,
};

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

double _statusProgress(OrderStatus status) => switch (status) {
  OrderStatus.reviewing => 0.15,
  OrderStatus.confirmed => 0.4,
  OrderStatus.ready => 0.65,
  OrderStatus.served => 0.82,
  OrderStatus.paid => 1.0,
  OrderStatus.voided => 0.0,
};
