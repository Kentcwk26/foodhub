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
                          TextField(
                            controller: search,
                            onChanged: (_) => setState(() {}),
                            decoration: InputDecoration(
                              prefixIcon: const Icon(Icons.search),
                              hintText: 'Search dishes, drinks or descriptions',
                              labelText: 'Search menu',
                              suffixIcon: search.text.isEmpty
                                  ? null
                                  : IconButton(
                                      tooltip: 'Clear search',
                                      onPressed: () {
                                        search.clear();
                                        setState(() {});
                                      },
                                      icon: const Icon(Icons.clear),
                                    ),
                            ),
                          ),
                          const SizedBox(height: 12),
                          _CategoryScroller(
                            categories: categories,
                            selectedId: categoryId,
                            onSelected: (id) => setState(() => categoryId = id),
                          ),
                          const SizedBox(height: 18),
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
                                                .contains(q) ||
                                            m.code.toLowerCase().contains(q)),
                                  )
                                  .toList();

                              if (filtered.isEmpty) {
                                return const _MenuMessage(
                                  icon: Icons.search_off_outlined,
                                  message:
                                      'No available menu items match your search.',
                                );
                              }

                              return Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  LayoutBuilder(
                                    builder: (context, gridConstraints) {
                                      final columns =
                                          gridConstraints.maxWidth >= 1000
                                          ? 3
                                          : gridConstraints.maxWidth >= 640
                                          ? 2
                                          : 1;
                                      const spacing = 12.0;
                                      final cardWidth =
                                          (gridConstraints.maxWidth -
                                              ((columns - 1) * spacing)) /
                                          columns;

                                      return Wrap(
                                        spacing: spacing,
                                        runSpacing: spacing,
                                        children: [
                                          for (final item in filtered)
                                            SizedBox(
                                              width: cardWidth,
                                              child: _MenuCard(item: item),
                                            ),
                                        ],
                                      );
                                    },
                                  ),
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
                  width: 360,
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
    final cart = ref.watch(cartProvider);
    final itemEntries = cart.entries
        .where((entry) => entry.value.item.id == item.id)
        .toList();
    final totalInCart = itemEntries.fold<int>(
      0,
      (sum, entry) => sum + entry.value.quantity,
    );
    final configurable = item.modifiers.isNotEmpty || item.options.isNotEmpty;
    final plainKey = cartLineKey(item);
    final current = configurable ? null : cart[plainKey];
    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.zero,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final imageWidth = (constraints.maxWidth * 0.36)
              .clamp(112.0, 170.0)
              .toDouble();

          return SizedBox(
            height: 190,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: imageWidth,
                  child: _ItemImage(item: item),
                ),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(14),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          item.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        Text(
                          item.code,
                          style: Theme.of(context).textTheme.labelSmall,
                        ),
                        if (item.description.isNotEmpty) ...[
                          const SizedBox(height: 5),
                          Text(
                            item.description,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: scheme.onSurfaceVariant,
                              height: 1.35,
                            ),
                          ),
                        ],
                        const Spacer(),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                formatMoney(item.priceCents),
                                style: Theme.of(context).textTheme.titleMedium
                                    ?.copyWith(
                                      color: scheme.primary,
                                      fontWeight: FontWeight.w800,
                                    ),
                              ),
                            ),
                            if (item.videoUrl != null)
                              IconButton.filledTonal(
                                tooltip: 'Watch video',
                                onPressed: () => showDialog<void>(
                                  context: context,
                                  builder: (_) => _VideoDialog(
                                    url: item.videoUrl!,
                                    title: item.name,
                                  ),
                                ),
                                icon: const Icon(Icons.play_arrow),
                              ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        if (totalInCart == 0)
                          FilledButton.icon(
                            onPressed: () => _add(context, ref),
                            icon: const Icon(Icons.add_shopping_cart, size: 19),
                            label: const Text('Add to Cart'),
                          )
                        else if (configurable || current == null)
                          Container(
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Text(
                                    '$totalInCart in cart',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                TextButton.icon(
                                  onPressed: () => _add(context, ref),
                                  icon: const Icon(Icons.add, size: 18),
                                  label: const Text('Add another'),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                IconButton(
                                  tooltip: 'Decrease quantity',
                                  onPressed: () => ref
                                      .read(cartProvider.notifier)
                                      .setQuantity(
                                        plainKey,
                                        current.quantity - 1,
                                      ),
                                  icon: const Icon(Icons.remove),
                                ),
                                Expanded(
                                  child: Text(
                                    '${current.quantity} in cart',
                                    textAlign: TextAlign.center,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Increase quantity',
                                  onPressed: () => ref
                                      .read(cartProvider.notifier)
                                      .setQuantity(
                                        plainKey,
                                        current.quantity + 1,
                                      ),
                                  icon: const Icon(Icons.add),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _add(BuildContext context, WidgetRef ref) async {
    if (item.modifiers.isEmpty && item.options.isEmpty) {
      ref.read(cartProvider.notifier).add(item);
      return;
    }

    final selected = await showDialog<_MenuCustomizationResult>(
      context: context,
      builder: (_) => _ModifierDialog(item),
    );

    if (selected != null) {
      ref
          .read(cartProvider.notifier)
          .add(item, modifiers: selected.modifiers, options: selected.options);
    }
  }
}

class _ItemImage extends StatelessWidget {
  const _ItemImage({required this.item});
  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget placeholder({bool broken = false}) => Container(
      color: scheme.surfaceContainerHighest,
      alignment: Alignment.center,
      child: Icon(
        broken ? Icons.broken_image_outlined : Icons.restaurant_menu,
        size: 48,
        color: scheme.onSurfaceVariant,
      ),
    );

    if (item.imageUrl == null || item.imageUrl!.trim().isEmpty) {
      return placeholder();
    }

    return Image.network(
      item.imageUrl!,
      fit: BoxFit.cover,
      gaplessPlayback: true,
      webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
      errorBuilder: (_, _, _) => placeholder(broken: true),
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
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  if (line.modifiers.isNotEmpty ||
                                      line.options.isNotEmpty) ...[
                                    const SizedBox(height: 3),
                                    Text(
                                      [
                                        ...line.modifiers.map(
                                          (modifier) => modifier.name,
                                        ),
                                        ...line.options.map(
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
                                  const SizedBox(height: 3),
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

String _customerOptionGroupKey(MenuOption option) =>
    option.group.trim().toLowerCase();

void _applyCustomerOptionSelection(
  List<MenuOption> options,
  Set<String> selectedIds,
  String optionId,
  bool selected,
) {
  MenuOption? option;
  for (final candidate in options) {
    if (candidate.id == optionId) {
      option = candidate;
      break;
    }
  }
  if (option == null) return;

  if (!selected) {
    selectedIds.remove(optionId);
    return;
  }

  final groupKey = _customerOptionGroupKey(option);
  if (groupKey.isNotEmpty) {
    for (final other in options) {
      if (other.id != optionId && _customerOptionGroupKey(other) == groupKey) {
        selectedIds.remove(other.id);
      }
    }
  }

  selectedIds.add(optionId);
}

class _MenuCustomizationResult {
  const _MenuCustomizationResult({
    required this.modifiers,
    required this.options,
  });

  final List<MenuModifier> modifiers;
  final List<MenuOption> options;
}

class _ModifierDialog extends StatefulWidget {
  const _ModifierDialog(this.item);
  final MenuItem item;

  @override
  State<_ModifierDialog> createState() => _ModifierDialogState();
}

class _ModifierDialogState extends State<_ModifierDialog> {
  String? selectedModifierId;
  final selectedOptionIds = <String>{};

  List<Widget> _buildGroupedCustomerOptions(BuildContext context) {
    final grouped = <String, List<MenuOption>>{};
    final ungrouped = <MenuOption>[];

    for (final option in widget.item.options) {
      final group = option.group.trim();
      if (group.isEmpty) {
        ungrouped.add(option);
      } else {
        grouped.putIfAbsent(group, () => <MenuOption>[]).add(option);
      }
    }

    String label(MenuOption option) => option.priceDeltaCents == 0
        ? option.name
        : '${option.name} (+${formatMoney(option.priceDeltaCents)})';

    return [
      for (final entry in grouped.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: 8, bottom: 6),
          child: Text(
            entry.key,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in entry.value)
              ChoiceChip(
                label: Text(label(option)),
                selected: selectedOptionIds.contains(option.id),
                onSelected: (selected) {
                  setState(() {
                    _applyCustomerOptionSelection(
                      widget.item.options,
                      selectedOptionIds,
                      option.id,
                      selected,
                    );
                  });
                },
              ),
          ],
        ),
      ],
      if (ungrouped.isNotEmpty) ...[
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final option in ungrouped)
              FilterChip(
                label: Text(label(option)),
                selected: selectedOptionIds.contains(option.id),
                onSelected: (selected) {
                  setState(() {
                    _applyCustomerOptionSelection(
                      widget.item.options,
                      selectedOptionIds,
                      option.id,
                      selected,
                    );
                  });
                },
              ),
          ],
        ),
      ],
    ];
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text('Customize ${widget.item.name}'),
    content: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (widget.item.modifiers.isNotEmpty) ...[
              Text('Modifier', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text('Choose one', style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 6),
              for (final modifier in widget.item.modifiers)
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: modifier.id,
                  groupValue: selectedModifierId,
                  title: Text(modifier.name),
                  subtitle: modifier.priceDeltaCents == 0
                      ? null
                      : Text('+${formatMoney(modifier.priceDeltaCents)}'),
                  onChanged: (value) =>
                      setState(() => selectedModifierId = value),
                ),
            ],
            if (widget.item.options.isNotEmpty) ...[
              if (widget.item.modifiers.isNotEmpty) const Divider(height: 24),
              Text('Options', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 2),
              Text(
                'Choose one per group; combine different groups',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 8),
              ..._buildGroupedCustomerOptions(context),
            ],
          ],
        ),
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
          _MenuCustomizationResult(
            modifiers: selectedModifierId == null
                ? const <MenuModifier>[]
                : widget.item.modifiers
                      .where((m) => m.id == selectedModifierId)
                      .toList(),
            options: widget.item.options
                .where((o) => selectedOptionIds.contains(o.id))
                .toList(),
          ),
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
