import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/constants/app_constants.dart';
import '../../core/layout/adaptive_layout.dart';
import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';

class CartScreen extends ConsumerWidget {
  const CartScreen({super.key, required this.token});
  final String token;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final cart = ref.watch(cartProvider);
    final lines = cart.values.toList();
    final subtotal = lines.fold<int>(
      0,
      (sum, line) => sum + line.lineTotalCents,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Your Cart')),
      body: lines.isEmpty
          ? _EmptyCart(token: token)
          : AdaptiveScrollPage(
              maxWidth: 900,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Review your order',
                            style: Theme.of(context).textTheme.headlineSmall,
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Adjust quantities or add kitchen notes before submitting.',
                            style: TextStyle(
                              color: Theme.of(
                                context,
                              ).colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (!context.isCompact)
                      OutlinedButton.icon(
                        onPressed: () => context.go('/q/$token'),
                        icon: const Icon(Icons.add),
                        label: const Text('Add more'),
                      ),
                  ],
                ),
                const SizedBox(height: 18),
                for (final line in lines) ...[
                  _CartLineCard(line: line),
                  const SizedBox(height: 10),
                ],
                const SizedBox(height: 8),
                _CartSummary(
                  subtotal: subtotal,
                  onClear: () => ref.read(cartProvider.notifier).clear(),
                  onSubmit: () => _submit(context, ref, lines),
                ),
                const SizedBox(height: 20),
              ],
            ),
    );
  }

  Future<void> _submit(
    BuildContext context,
    WidgetRef ref,
    List<CartLine> lines,
  ) async {
    try {
      final orderId = await ref
          .read(orderRepositoryProvider)
          .submitCustomerOrder(qrToken: token, lines: List<CartLine>.of(lines));
      ref.read(cartProvider.notifier).clear();
      if (context.mounted) context.go('/q/$token/orders/$orderId');
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}

class _CartLineCard extends ConsumerWidget {
  const _CartLineCard({required this.line});
  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(context.isCompact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.restaurant_outlined,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.item.name,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 3),
                      Text(
                        formatMoney(line.item.priceCents),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                      if (line.modifiers.isNotEmpty) ...[
                        const SizedBox(height: 5),
                        Text(
                          line.modifiers.map((m) => m.name).join(' • '),
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ],
                  ),
                ),
                Text(
                  formatMoney(line.lineTotalCents),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Container(
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: 'Decrease quantity',
                        onPressed: () => ref
                            .read(cartProvider.notifier)
                            .setQuantity(line.item.id, line.quantity - 1),
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 34,
                        child: Text(
                          '${line.quantity}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Increase quantity',
                        onPressed:
                            line.quantity >= AppConstants.maxCustomerQuantity
                            ? null
                            : () => ref
                                  .read(cartProvider.notifier)
                                  .setQuantity(line.item.id, line.quantity + 1),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                context.isCompact
                    ? IconButton(
                        tooltip: 'Remove item',
                        onPressed: () => ref
                            .read(cartProvider.notifier)
                            .remove(line.item.id),
                        icon: const Icon(Icons.delete_outline),
                      )
                    : TextButton.icon(
                        onPressed: () => ref
                            .read(cartProvider.notifier)
                            .remove(line.item.id),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove'),
                      ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: line.notes,
              maxLines: 2,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.sticky_note_2_outlined),
                labelText: 'Special request / kitchen note',
                hintText: 'Example: No onion',
              ),
              onChanged: (value) =>
                  ref.read(cartProvider.notifier).setNotes(line.item.id, value),
            ),
          ],
        ),
      ),
    );
  }
}

class _CartSummary extends StatelessWidget {
  const _CartSummary({
    required this.subtotal,
    required this.onClear,
    required this.onSubmit,
  });

  final int subtotal;
  final VoidCallback onClear;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      child: Padding(
        padding: EdgeInsets.all(context.isCompact ? 16 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Estimated subtotal',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                Text(
                  formatMoney(subtotal),
                  style: Theme.of(
                    context,
                  ).textTheme.headlineSmall?.copyWith(color: scheme.primary),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Final charges, tax and rounding are calculated by FoodHub during settlement.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            if (context.isCompact) ...[
              FilledButton.icon(
                onPressed: onSubmit,
                icon: const Icon(Icons.send),
                label: const Text('Submit Order'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: onClear,
                child: const Text('Clear Cart'),
              ),
            ] else
              Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  OutlinedButton(
                    onPressed: onClear,
                    child: const Text('Clear Cart'),
                  ),
                  const SizedBox(width: 10),
                  FilledButton.icon(
                    onPressed: onSubmit,
                    icon: const Icon(Icons.send),
                    label: const Text('Submit Order'),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

class _EmptyCart extends StatelessWidget {
  const _EmptyCart({required this.token});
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
                Icons.shopping_cart_outlined,
                size: 50,
                color: Theme.of(context).colorScheme.primary,
              ),
              const SizedBox(height: 14),
              Text(
                'Your cart is empty',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 8),
              const Text(
                'Browse the menu and add something you like.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 18),
              FilledButton.icon(
                onPressed: () => context.go('/q/$token'),
                icon: const Icon(Icons.restaurant_menu),
                label: const Text('Browse Menu'),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
