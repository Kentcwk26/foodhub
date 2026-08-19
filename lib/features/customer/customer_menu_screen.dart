import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:video_player/video_player.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';

class CustomerMenuScreen extends ConsumerStatefulWidget {
  const CustomerMenuScreen({super.key, required this.token});
  final String token;

  @override
  ConsumerState<CustomerMenuScreen> createState() => _CustomerMenuScreenState();
}

class _CustomerMenuScreenState extends ConsumerState<CustomerMenuScreen> {
  final search = TextEditingController();
  String? categoryId;
  Object? authError;

  @override
  void initState() {
    super.initState();
    Future.microtask(() async {
      try {
        await ref.read(orderRepositoryProvider).ensureAnonymousCustomer();
      } catch (e) {
        if (mounted) setState(() => authError = e);
      }
    });
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final session = ref.watch(qrSessionProvider(widget.token));
    final menuAsync = ref.watch(availableMenuItemsProvider);
    final categories =
        ref.watch(menuCategoriesProvider).value ?? const <MenuCategory>[];
    final cart = ref.watch(cartProvider);
    final qty = cart.values.fold<int>(0, (sum, line) => sum + line.quantity);
    final subtotal = cart.values.fold<int>(
      0,
      (sum, line) => sum + line.lineTotalCents,
    );

    return session.when(
      loading: () =>
          const Scaffold(body: Center(child: CircularProgressIndicator())),
      error: (e, _) => _CustomerStateScreen(
        icon: Icons.qr_code_scanner,
        title: 'QR session error',
        message: '$e',
      ),
      data: (qr) {
        if (qr == null || !qr.active) {
          return const _CustomerStateScreen(
            icon: Icons.qr_code_2,
            title: 'Ordering session closed',
            message:
                'This FoodHub QR ordering session is inactive or no longer valid. Please ask a staff member for a new table QR code.',
          );
        }
        if (authError != null) {
          return _CustomerStateScreen(
            icon: Icons.person_off_outlined,
            title: 'Guest session unavailable',
            message: 'Could not create guest session: $authError',
          );
        }

        final desktop = MediaQuery.sizeOf(context).width >= 980;
        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    Icons.local_dining,
                    color: Theme.of(context).colorScheme.onPrimary,
                    size: 19,
                  ),
                ),
                const SizedBox(width: 10),
                Flexible(child: Text('FoodHub · Table ${qr.tableNumber}')),
              ],
            ),
            actions: [
              if (context.isCompact) ...[
                IconButton(
                  tooltip: 'My Orders',
                  onPressed: () => context.go('/q/${widget.token}/orders'),
                  icon: const Icon(Icons.receipt_long_outlined),
                ),
                IconButton(
                  tooltip: 'Ask FoodHub',
                  onPressed: () => context.go('/q/${widget.token}/ask'),
                  icon: const Icon(Icons.auto_awesome_outlined),
                ),
              ] else ...[
                TextButton.icon(
                  onPressed: () => context.go('/q/${widget.token}/orders'),
                  icon: const Icon(Icons.receipt_long_outlined),
                  label: const Text('My Orders'),
                ),
                const SizedBox(width: 4),
                Padding(
                  padding: const EdgeInsets.only(right: 10),
                  child: TextButton.icon(
                    onPressed: () => context.go('/q/${widget.token}/ask'),
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Ask FoodHub'),
                  ),
                ),
              ],
            ],
          ),
          bottomNavigationBar: desktop
              ? null
              : _MobileCartBar(
                  qty: qty,
                  subtotal: subtotal,
                  onTap: qty == 0
                      ? null
                      : () => context.go('/q/${widget.token}/cart'),
                ),
          body: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: ListView(
                  children: [
                    AdaptivePage(
                      maxWidth: 1120,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _CustomerMenuHero(tableNumber: qr.tableNumber),
                          const SizedBox(height: 18),
                          TextField(
                            controller: search,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.search),
                              hintText: 'Search dishes, drinks or descriptions',
                              labelText: 'Search menu',
                            ),
                          ),
                          const SizedBox(height: 12),
                          _CategoryScroller(
                            categories: categories,
                            selectedId: categoryId,
                            onSelected: (id) => setState(() => categoryId = id),
                          ),
                          const SizedBox(height: 18),
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  categoryId == null
                                      ? 'Available now'
                                      : categories
                                                .where(
                                                  (c) => c.id == categoryId,
                                                )
                                                .map((c) => c.name)
                                                .firstOrNull ??
                                            'Available now',
                                  style: Theme.of(
                                    context,
                                  ).textTheme.headlineSmall,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          menuAsync.when(
                            loading: () => const Padding(
                              padding: EdgeInsets.symmetric(vertical: 48),
                              child: Center(child: CircularProgressIndicator()),
                            ),
                            error: (e, _) => _MenuMessage(
                              icon: Icons.error_outline,
                              message: '$e',
                            ),
                            data: (items) {
                              final q = search.text.trim().toLowerCase();
                              final filtered = items
                                  .where(
                                    (m) =>
                                        (categoryId == null ||
                                            m.categoryId == categoryId) &&
                                        (q.isEmpty ||
                                            m.name.toLowerCase().contains(q) ||
                                            m.description
                                                .toLowerCase()
                                                .contains(q)),
                                  )
                                  .toList();

                              if (filtered.isEmpty) {
                                return const _MenuMessage(
                                  icon: Icons.search_off_outlined,
                                  message:
                                      'No available menu items match your search.',
                                );
                              }

                              return ResponsiveGrid(
                                minItemWidth: context.isCompact ? 320 : 278,
                                spacing: 12,
                                runSpacing: 12,
                                children: [
                                  for (final item in filtered)
                                    _MenuCard(item: item),
                                ],
                              );
                            },
                          ),
                          const SizedBox(height: 28),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              if (desktop)
                SizedBox(
                  width: 330,
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.surface,
                      border: Border(
                        left: BorderSide(
                          color: Theme.of(context).colorScheme.outlineVariant,
                        ),
                      ),
                    ),
                    child: _DesktopCartPanel(
                      token: widget.token,
                      qty: qty,
                      subtotal: subtotal,
                      cart: cart,
                    ),
                  ),
                ),
            ],
          ),
        );
      },
    );
  }
}

class _CustomerMenuHero extends StatelessWidget {
  const _CustomerMenuHero({required this.tableNumber});
  final int tableNumber;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: EdgeInsets.all(context.isCompact ? 18 : 24),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order from your table',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Browse the live menu, customize your items and send them directly to the kitchen.',
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
          if (!context.isCompact) ...[
            const SizedBox(width: 24),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
              decoration: BoxDecoration(
                color: scheme.surface.withValues(alpha: 0.76),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  Text('TABLE', style: Theme.of(context).textTheme.labelMedium),
                  Text(
                    '$tableNumber',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _CategoryScroller extends StatelessWidget {
  const _CategoryScroller({
    required this.categories,
    required this.selectedId,
    required this.onSelected,
  });

  final List<MenuCategory> categories;
  final String? selectedId;
  final ValueChanged<String?> onSelected;

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: ChoiceChip(
              label: const Text('All'),
              selected: selectedId == null,
              onSelected: (_) => onSelected(null),
            ),
          ),
          for (final category in categories)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(category.name),
                selected: selectedId == category.id,
                onSelected: (_) => onSelected(category.id),
              ),
            ),
        ],
      ),
    );
  }
}

class _MenuCard extends ConsumerWidget {
  const _MenuCard({required this.item});
  final MenuItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final current = ref.watch(cartProvider)[item.id];
    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = constraints.maxWidth < 500;
          final media = _ItemImage(item: item, horizontal: horizontal);
          final content = Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(item.name, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 4),
                Text(
                  item.description,
                  maxLines: horizontal ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        formatMoney(item.priceCents),
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(color: scheme.primary),
                      ),
                    ),
                    if (item.videoUrl != null)
                      IconButton(
                        tooltip: 'Watch video',
                        onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => _VideoDialog(
                            url: item.videoUrl!,
                            title: item.name,
                          ),
                        ),
                        icon: const Icon(Icons.play_circle_outline),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                if (current == null)
                  FilledButton.icon(
                    onPressed: () => _add(context, ref),
                    icon: const Icon(Icons.add_shopping_cart, size: 19),
                    label: const Text('Add'),
                  )
                else
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Decrease quantity',
                          onPressed: () => ref
                              .read(cartProvider.notifier)
                              .setQuantity(item.id, current.quantity - 1),
                          icon: const Icon(Icons.remove),
                        ),
                        Expanded(
                          child: Text(
                            '${current.quantity} in cart',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Increase quantity',
                          onPressed: () => ref
                              .read(cartProvider.notifier)
                              .setQuantity(item.id, current.quantity + 1),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          );
          if (horizontal) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 116, height: 180, child: media),
                Expanded(child: content),
              ],
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 175, child: media),
              content,
            ],
          );
        },
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    if (item.modifiers.isEmpty) {
      ref.read(cartProvider.notifier).add(item);
      return;
    }
    final selected = await showDialog<List<MenuModifier>>(
      context: context,
      builder: (_) => _ModifierDialog(item),
    );
    if (selected != null) {
      ref.read(cartProvider.notifier).add(item, modifiers: selected);
    }
  }
}

class _ItemImage extends StatelessWidget {
  const _ItemImage({required this.item, required this.horizontal});
  final MenuItem item;
  final bool horizontal;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (item.imageUrl == null) {
      return Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(
          Icons.restaurant_menu,
          size: horizontal ? 36 : 46,
          color: scheme.onSurfaceVariant,
        ),
      );
    }
    return Image.network(
      item.imageUrl!,
      fit: BoxFit.cover,
      errorBuilder: (_, _, _) => Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: const Icon(Icons.broken_image_outlined),
      ),
    );
  }
}

class _DesktopCartPanel extends StatelessWidget {
  const _DesktopCartPanel({
    required this.token,
    required this.qty,
    required this.subtotal,
    required this.cart,
  });

  final String token;
  final int qty;
  final int subtotal;
  final Map<String, CartLine> cart;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final lines = cart.values.toList();
    return SafeArea(
      left: false,
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: Icon(
                    Icons.shopping_bag_outlined,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Your Cart',
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        '$qty item(s)',
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            Expanded(
              child: lines.isEmpty
                  ? Center(
                      child: Text(
                        'Your cart is empty.\nAdd something you like.',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      itemCount: lines.length,
                      separatorBuilder: (_, _) => const Divider(height: 20),
                      itemBuilder: (context, index) {
                        final line = lines[index];
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 30,
                              height: 30,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: scheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(9),
                              ),
                              child: Text('${line.quantity}×'),
                            ),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    line.item.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  Text(
                                    formatMoney(line.lineTotalCents),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.labelLarge,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        );
                      },
                    ),
            ),
            const Divider(height: 28),
            Row(
              children: [
                const Expanded(child: Text('Estimated subtotal')),
                Text(
                  formatMoney(subtotal),
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 14),
            FilledButton.icon(
              onPressed: qty == 0 ? null : () => context.go('/q/$token/cart'),
              icon: const Icon(Icons.arrow_forward),
              label: const Text('Review Cart'),
            ),
          ],
        ),
      ),
    );
  }
}

class _MobileCartBar extends StatelessWidget {
  const _MobileCartBar({
    required this.qty,
    required this.subtotal,
    required this.onTap,
  });

  final int qty;
  final int subtotal;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 10,
      color: Theme.of(context).colorScheme.surface,
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
          child: FilledButton(
            onPressed: onTap,
            child: Row(
              children: [
                Badge(
                  isLabelVisible: qty > 0,
                  label: Text('$qty'),
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(qty == 0 ? 'Your cart is empty' : 'View Cart'),
                ),
                Text(formatMoney(subtotal)),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _MenuMessage extends StatelessWidget {
  const _MenuMessage({required this.icon, required this.message});
  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(28),
      child: Column(
        children: [
          Icon(
            icon,
            size: 42,
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
          const SizedBox(height: 10),
          Text(message, textAlign: TextAlign.center),
        ],
      ),
    ),
  );
}

class _CustomerStateScreen extends StatelessWidget {
  const _CustomerStateScreen({
    required this.icon,
    required this.title,
    required this.message,
  });

  final IconData icon;
  final String title;
  final String message;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SafeArea(
      child: Center(
        child: AdaptivePage(
          maxWidth: 560,
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    icon,
                    size: 52,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(title, style: Theme.of(context).textTheme.headlineSmall),
                  const SizedBox(height: 8),
                  Text(message, textAlign: TextAlign.center),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

class _ModifierDialog extends StatefulWidget {
  const _ModifierDialog(this.item);
  final MenuItem item;

  @override
  State<_ModifierDialog> createState() => _ModifierDialogState();
}

class _ModifierDialogState extends State<_ModifierDialog> {
  final selected = <String>{};

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Customize ${widget.item.name}'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: widget.item.modifiers
            .map(
              (m) => CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: selected.contains(m.id),
                title: Text(m.name),
                subtitle: m.priceDeltaCents == 0
                    ? null
                    : Text('+${formatMoney(m.priceDeltaCents)}'),
                onChanged: (v) => setState(
                  () => v == true ? selected.add(m.id) : selected.remove(m.id),
                ),
              ),
            )
            .toList(),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(
          context,
          widget.item.modifiers.where((m) => selected.contains(m.id)).toList(),
        ),
        child: const Text('Add to Cart'),
      ),
    ],
  );
}

class _VideoDialog extends StatefulWidget {
  const _VideoDialog({required this.url, required this.title});
  final String url;
  final String title;

  @override
  State<_VideoDialog> createState() => _VideoDialogState();
}

class _VideoDialogState extends State<_VideoDialog> {
  late final VideoPlayerController controller;
  late final Future<void> init;

  @override
  void initState() {
    super.initState();
    controller = VideoPlayerController.networkUrl(Uri.parse(widget.url));
    init = controller.initialize();
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 620),
      child: FutureBuilder<void>(
        future: init,
        builder: (_, snap) {
          if (snap.connectionState != ConnectionState.done) {
            return const SizedBox(
              height: 260,
              child: Center(child: CircularProgressIndicator()),
            );
          }
          if (snap.hasError) {
            return SizedBox(
              height: 180,
              child: Center(child: Text('Could not load video: ${snap.error}')),
            );
          }
          return AspectRatio(
            aspectRatio: controller.value.aspectRatio == 0
                ? 16 / 9
                : controller.value.aspectRatio,
            child: VideoPlayer(controller),
          );
        },
      ),
    ),
    actions: [
      IconButton(
        onPressed: () => setState(
          () => controller.value.isPlaying
              ? controller.pause()
              : controller.play(),
        ),
        icon: Icon(controller.value.isPlaying ? Icons.pause : Icons.play_arrow),
      ),
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Close'),
      ),
    ],
  );
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
