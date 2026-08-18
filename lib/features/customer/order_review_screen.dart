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
          if (order == null)
            return const Center(child: Text('Order not found.'));
          if (order.qrToken != widget.token)
            return const Center(
              child: Text('This order does not belong to this QR session.'),
            );
          final status = order.effectiveStatus();
          final reviewOpen = order.isReviewOpen();
          final remaining = reviewOpen
              ? order.reviewEndsAt!.difference(DateTime.now())
              : Duration.zero;
          return AdaptiveScrollPage(
            maxWidth: 860,
            children: [
              Card(
                child: Padding(
                  padding: EdgeInsets.all(context.isCompact ? 16 : 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _statusTitle(status),
                        style: Theme.of(context).textTheme.headlineSmall,
                      ),
                      const SizedBox(height: 6),
                      Text(_statusMessage(status, reviewOpen)),
                      if (reviewOpen) ...[
                        const SizedBox(height: 10),
                        LinearProgressIndicator(
                          value:
                              (remaining.inSeconds /
                                      const Duration(minutes: 5).inSeconds)
                                  .clamp(0, 1)
                                  .toDouble(),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          'Review time remaining: ${remaining.inMinutes}:${(remaining.inSeconds % 60).toString().padLeft(2, '0')}',
                        ),
                      ],
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 12),
              itemsAsync.when(
                loading: () => const LinearProgressIndicator(),
                error: (e, _) => Text('$e'),
                data: (items) => Column(
                  children: [
                    for (final item in items)
                      Card(
                        margin: const EdgeInsets.only(bottom: 8),
                        child: ListTile(
                          title: Text('${item.quantity}× ${item.name}'),
                          subtitle: Text(
                            [
                              if (item.modifiers.isNotEmpty)
                                item.modifiers.map((m) => m.name).join(', '),
                              if (item.notes.isNotEmpty) 'Note: ${item.notes}',
                            ].join('\n'),
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(formatMoney(item.lineTotalCents)),
                              if (reviewOpen)
                                IconButton(
                                  onPressed: () => _editItem(context, item),
                                  icon: const Icon(Icons.edit_outlined),
                                  tooltip: 'Edit quantity/note',
                                ),
                            ],
                          ),
                        ),
                      ),
                    if (items.isNotEmpty)
                      Align(
                        alignment: Alignment.centerRight,
                        child: Text(
                          'Subtotal ${formatMoney(items.fold<int>(0, (sum, i) => sum + i.lineTotalCents))}',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (reviewOpen)
                context.isCompact
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          FilledButton(
                            onPressed: () => _confirm(context),
                            child: const Text('Confirm Early'),
                          ),
                          const SizedBox(height: 8),
                          OutlinedButton(
                            onPressed: () => _cancel(context),
                            child: const Text('Cancel Order'),
                          ),
                        ],
                      )
                    : Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        alignment: WrapAlignment.end,
                        children: [
                          OutlinedButton(
                            onPressed: () => _cancel(context),
                            child: const Text('Cancel Order'),
                          ),
                          FilledButton(
                            onPressed: () => _confirm(context),
                            child: const Text('Confirm Early'),
                          ),
                        ],
                      ),
              const SizedBox(height: 12),
              context.isCompact
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        FilledButton(
                          onPressed: () => context.go('/q/${widget.token}'),
                          child: const Text('Order More Food'),
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton(
                          onPressed: () =>
                              context.go('/q/${widget.token}/orders'),
                          child: const Text('My Orders'),
                        ),
                      ],
                    )
                  : Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      alignment: WrapAlignment.end,
                      children: [
                        OutlinedButton(
                          onPressed: () =>
                              context.go('/q/${widget.token}/orders'),
                          child: const Text('My Orders'),
                        ),
                        FilledButton(
                          onPressed: () => context.go('/q/${widget.token}'),
                          child: const Text('Order More Food'),
                        ),
                      ],
                    ),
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
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _cancel(BuildContext context) async {
    try {
      await ref
          .read(orderRepositoryProvider)
          .cancelCustomerOrder(widget.orderId);
    } catch (e) {
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
    }
  }

  Future<void> _confirm(BuildContext context) async {
    try {
      await ref
          .read(orderRepositoryProvider)
          .confirmCustomerOrder(widget.orderId);
    } catch (e) {
      if (context.mounted)
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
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
  String _statusMessage(
    OrderStatus status,
    bool reviewOpen,
  ) => switch (status) {
    OrderStatus.reviewing when reviewOpen =>
      'You can edit quantities or notes, cancel the order, or confirm it early during the five-minute review window.',
    OrderStatus.reviewing =>
      'The review window has ended and the kitchen can proceed.',
    OrderStatus.confirmed => 'The kitchen is preparing your order.',
    OrderStatus.ready => 'Your order is ready for service.',
    OrderStatus.served => 'Your order has been served.',
    OrderStatus.paid => 'This order has been paid.',
    OrderStatus.voided => 'This order was cancelled during the review window.',
  };
}
