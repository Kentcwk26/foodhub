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
    final entries = cart.entries.toList();
    final lines = entries.map((entry) => entry.value).toList();
    final subtotal = lines.fold<int>(
      0,
      (sum, line) => sum + line.lineTotalCents,
    );
    final totalQuantity = lines.fold<int>(
      0,
      (sum, line) => sum + line.quantity,
    );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Your Cart'),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: context.isCompact
                ? IconButton(
                    tooltip: 'Add more items',
                    onPressed: () => context.go('/q/$token'),
                    icon: const Icon(Icons.add_shopping_cart_outlined),
                  )
                : TextButton.icon(
                    onPressed: () => context.go('/q/$token'),
                    icon: const Icon(Icons.add),
                    label: const Text('Add More'),
                  ),
          ),
        ],
      ),
      body: lines.isEmpty
          ? _EmptyCart(token: token)
          : LayoutBuilder(
              builder: (context, constraints) {
                final wide = constraints.maxWidth >= 900;

                return Center(
                  child: SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      context.isCompact ? 14 : 22,
                      18,
                      context.isCompact ? 14 : 22,
                      28,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _CartHeader(
                          totalQuantity: totalQuantity,
                          subtotal: subtotal,
                        ),
                        const SizedBox(height: 16),
                        if (wide)
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  children: [
                                    for (final entry in entries) ...[
                                      _CartLineCard(
                                        lineKey: entry.key,
                                        line: entry.value,
                                      ),
                                      const SizedBox(height: 12),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(width: 16),
                              SizedBox(
                                width: 330,
                                child: _CartSummary(
                                  subtotal: subtotal,
                                  totalQuantity: totalQuantity,
                                  lines: lines,
                                  onClear: () =>
                                      ref.read(cartProvider.notifier).clear(),
                                  onSubmit: () => _submit(context, ref, lines),
                                ),
                              ),
                            ],
                          )
                        else ...[
                          for (final entry in entries) ...[
                            _CartLineCard(
                              lineKey: entry.key,
                              line: entry.value,
                            ),
                            const SizedBox(height: 12),
                          ],
                          const SizedBox(height: 2),
                          _CartSummary(
                            subtotal: subtotal,
                            totalQuantity: totalQuantity,
                            lines: lines,
                            onClear: () =>
                                ref.read(cartProvider.notifier).clear(),
                            onSubmit: () => _submit(context, ref, lines),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }

  Future<void> _submit(
    BuildContext context,
    WidgetRef ref,
    List<CartLine> lines,
  ) async {
    try {
      final orderIds = await ref
          .read(orderRepositoryProvider)
          .submitCustomerOrder(qrToken: token, lines: List<CartLine>.of(lines));

      ref.read(cartProvider.notifier).clear();

      if (context.mounted) {
        if (orderIds.length == 1) {
          context.go('/q/$token/orders/${orderIds.single}');
        } else {
          context.go('/q/$token/orders');
        }
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(e.toString())));
      }
    }
  }
}

class _CartHeader extends StatelessWidget {
  const _CartHeader({required this.totalQuantity, required this.subtotal});

  final int totalQuantity;
  final int subtotal;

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
            child: Icon(Icons.shopping_bag_outlined, color: scheme.onPrimary),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Review your order',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '$totalQuantity item${totalQuantity == 1 ? '' : 's'} · '
                  '${formatMoney(subtotal)} estimated subtotal',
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

class _CartLineCard extends ConsumerWidget {
  const _CartLineCard({required this.lineKey, required this.line});

  final String lineKey;
  final CartLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: EdgeInsets.all(context.isCompact ? 14 : 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _CartItemImage(item: line.item),
                const SizedBox(width: 13),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        line.item.name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      if (line.modifiers.isNotEmpty ||
                          line.options.isNotEmpty) ...[
                        const SizedBox(height: 7),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final modifier in line.modifiers)
                              _CartOptionChip(
                                icon: Icons.radio_button_checked,
                                label: modifier.name,
                              ),
                            for (final option in line.options)
                              _CartOptionChip(
                                icon: Icons.check_box_outlined,
                                label: option.name,
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Text(
                  formatMoney(line.lineTotalCents),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            _LineOrderTypeSelector(
              takeaway: line.takeaway,
              onChanged: (takeaway) => ref
                  .read(cartProvider.notifier)
                  .setTakeaway(lineKey, takeaway),
            ),
            const SizedBox(height: 12),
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
                            .setQuantity(lineKey, line.quantity - 1),
                        icon: const Icon(Icons.remove),
                      ),
                      SizedBox(
                        width: 38,
                        child: Text(
                          '${line.quantity}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Increase quantity',
                        onPressed:
                            line.quantity >= AppConstants.maxCustomerQuantity
                            ? null
                            : () => ref
                                  .read(cartProvider.notifier)
                                  .setQuantity(lineKey, line.quantity + 1),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                ),
                const Spacer(),
                context.isCompact
                    ? IconButton(
                        tooltip: 'Remove item',
                        onPressed: () =>
                            ref.read(cartProvider.notifier).remove(lineKey),
                        icon: Icon(Icons.delete_outline, color: scheme.error),
                      )
                    : TextButton.icon(
                        onPressed: () =>
                            ref.read(cartProvider.notifier).remove(lineKey),
                        icon: const Icon(Icons.delete_outline),
                        label: const Text('Remove'),
                        style: TextButton.styleFrom(
                          foregroundColor: scheme.error,
                        ),
                      ),
              ],
            ),
            const SizedBox(height: 12),
            TextFormField(
              initialValue: line.notes,
              maxLines: 2,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.edit_note_outlined),
                labelText: 'Special request / kitchen note',
                hintText: 'Example: No onion',
              ),
              onChanged: (value) =>
                  ref.read(cartProvider.notifier).setNotes(lineKey, value),
            ),
          ],
        ),
      ),
    );
  }
}

class _LineOrderTypeSelector extends StatelessWidget {
  const _LineOrderTypeSelector({
    required this.takeaway,
    required this.onChanged,
  });

  final bool takeaway;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SegmentedButton<bool>(
    showSelectedIcon: false,
    segments: const [
      ButtonSegment<bool>(
        value: false,
        icon: Icon(Icons.table_restaurant_outlined, size: 17),
        label: Text('Dine-in'),
      ),
      ButtonSegment<bool>(
        value: true,
        icon: Icon(Icons.takeout_dining_outlined, size: 17),
        label: Text('Takeaway'),
      ),
    ],
    selected: {takeaway},
    onSelectionChanged: (selection) {
      if (selection.isNotEmpty) onChanged(selection.first);
    },
    style: const ButtonStyle(
      visualDensity: VisualDensity.compact,
      tapTargetSize: MaterialTapTargetSize.shrinkWrap,
    ),
  );
}

class _CartItemImage extends StatelessWidget {
  const _CartItemImage({required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final size = context.isCompact ? 68.0 : 78.0;

    Widget placeholder() => Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(Icons.restaurant_menu, color: scheme.onSurfaceVariant),
    );

    return ClipRRect(
      borderRadius: BorderRadius.circular(15),
      child: SizedBox(
        width: size,
        height: size,
        child: item.imageUrl == null || item.imageUrl!.trim().isEmpty
            ? placeholder()
            : Image.network(
                item.imageUrl!,
                fit: BoxFit.cover,
                gaplessPlayback: true,
                webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
                errorBuilder: (_, _, _) => placeholder(),
              ),
      ),
    );
  }
}

class _CartOptionChip extends StatelessWidget {
  const _CartOptionChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
    decoration: BoxDecoration(
      color: Theme.of(context).colorScheme.surfaceContainerHighest,
      borderRadius: BorderRadius.circular(9),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 14),
        const SizedBox(width: 5),
        Text(label, style: Theme.of(context).textTheme.bodySmall),
      ],
    ),
  );
}

class _CartSummary extends StatelessWidget {
  const _CartSummary({
    required this.subtotal,
    required this.totalQuantity,
    required this.lines,
    required this.onClear,
    required this.onSubmit,
  });

  final int subtotal;
  final int totalQuantity;
  final List<CartLine> lines;
  final VoidCallback onClear;
  final VoidCallback onSubmit;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: EdgeInsets.all(context.isCompact ? 16 : 20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Order Summary',
              style: Theme.of(
                context,
              ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Expanded(child: Text('Items')),
                Text('$totalQuantity'),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: Text('Dine-in items')),
                Text(
                  '${lines.where((line) => !line.takeaway).fold<int>(0, (sum, line) => sum + line.quantity)}',
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Expanded(child: Text('Takeaway items')),
                Text(
                  '${lines.where((line) => line.takeaway).fold<int>(0, (sum, line) => sum + line.quantity)}',
                ),
              ],
            ),
            const Divider(height: 24),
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
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'Final charges, tax and rounding are calculated by FoodHub during settlement.',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
            const SizedBox(height: 18),
            FilledButton.icon(
              onPressed: onSubmit,
              icon: const Icon(Icons.send_outlined),
              label: const Text('Submit Order'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onClear,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('Clear Cart'),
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
                  Icons.shopping_cart_outlined,
                  size: 36,
                  color: Theme.of(context).colorScheme.onPrimaryContainer,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Your cart is empty',
                style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 8),
              const Text(
                'Browse the menu and add something you like.',
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 20),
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
