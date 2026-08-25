import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/layout/adaptive_layout.dart';
import '../../core/utils/money.dart';
import '../../data/repositories/billing_service.dart';
import '../../domain/models/models.dart';

String _optionGroupKey(MenuOption option) => option.group.trim().toLowerCase();

void _applyGroupedOptionSelection(
  List<MenuOption> options,
  Set<String> selectedIds,
  String optionId,
  bool selected,
) {
  final option = options.where((o) => o.id == optionId).firstOrNull;
  if (option == null) return;

  if (!selected) {
    selectedIds.remove(optionId);
    return;
  }

  final groupKey = _optionGroupKey(option);
  if (groupKey.isNotEmpty) {
    for (final other in options) {
      if (other.id != optionId && _optionGroupKey(other) == groupKey) {
        selectedIds.remove(other.id);
      }
    }
  }

  selectedIds.add(optionId);
}

class StaffOrderDraft {
  const StaffOrderDraft({required this.lines, this.customerName = ''});

  final List<CartLine> lines;
  final String customerName;
}

Future<StaffOrderDraft?> showStaffOrderBuilder(
  BuildContext context, {
  required List<MenuItem> menu,
  required List<MenuCategory> categories,
  bool askCustomerName = false,
  String title = 'Add Order',
}) {
  return Navigator.of(context, rootNavigator: true).push<StaffOrderDraft>(
    MaterialPageRoute(
      builder: (_) => _StaffOrderBuilderScreen(
        menu: menu,
        categories: categories,
        askCustomerName: askCustomerName,
        title: title,
      ),
    ),
  );
}

class _StaffOrderBuilderScreen extends StatefulWidget {
  const _StaffOrderBuilderScreen({
    required this.menu,
    required this.categories,
    required this.askCustomerName,
    required this.title,
  });

  final List<MenuItem> menu;
  final List<MenuCategory> categories;
  final bool askCustomerName;
  final String title;

  @override
  State<_StaffOrderBuilderScreen> createState() =>
      _StaffOrderBuilderScreenState();
}

class _StaffOrderBuilderScreenState extends State<_StaffOrderBuilderScreen> {
  final _search = TextEditingController();
  final _customer = TextEditingController();
  final Map<String, int> _qty = {};
  final Map<String, TextEditingController> _notes = {};
  final Map<String, Set<String>> _selectedModifiers = {};
  final Map<String, Set<String>> _selectedOptions = {};

  String? _categoryId;

  @override
  void dispose() {
    _search.dispose();
    _customer.dispose();
    for (final controller in _notes.values) {
      controller.dispose();
    }
    super.dispose();
  }

  List<MenuItem> get _availableMenu =>
      widget.menu.where((item) => item.available).toList();

  List<MenuItem> get _filteredMenu {
    final query = _search.text.trim().toLowerCase();

    return _availableMenu.where((item) {
      final categoryMatches =
          _categoryId == null || item.categoryId == _categoryId;
      final queryMatches =
          query.isEmpty ||
          item.name.toLowerCase().contains(query) ||
          item.description.toLowerCase().contains(query) ||
          _categoryName(item.categoryId).toLowerCase().contains(query);
      return categoryMatches && queryMatches;
    }).toList();
  }

  int get _totalQuantity =>
      _qty.values.fold<int>(0, (total, quantity) => total + quantity);

  int get _subtotal {
    var total = 0;

    for (final item in widget.menu) {
      final quantity = _qty[item.id] ?? 0;
      if (quantity <= 0) continue;

      final selectedModifierIds =
          _selectedModifiers[item.id] ?? const <String>{};
      final selectedOptionIds = _selectedOptions[item.id] ?? const <String>{};

      final modifierDelta = item.modifiers
          .where((modifier) => selectedModifierIds.contains(modifier.id))
          .fold<int>(0, (sum, modifier) => sum + modifier.priceDeltaCents);

      final optionDelta = item.options
          .where((option) => selectedOptionIds.contains(option.id))
          .fold<int>(0, (sum, option) => sum + option.priceDeltaCents);

      total += (item.priceCents + modifierDelta + optionDelta) * quantity;
    }

    return total;
  }

  String _categoryName(String categoryId) {
    for (final category in widget.categories) {
      if (category.id == categoryId) return category.name;
    }
    return 'Other';
  }

  TextEditingController _noteController(String itemId) {
    return _notes.putIfAbsent(itemId, TextEditingController.new);
  }

  Set<String> _modifierSelection(String itemId) {
    return _selectedModifiers.putIfAbsent(itemId, () => <String>{});
  }

  Set<String> _optionSelection(String itemId) {
    return _selectedOptions.putIfAbsent(itemId, () => <String>{});
  }

  void _setQuantity(MenuItem item, int value) {
    final next = value.clamp(0, AppConstants.maxCustomerQuantity).toInt();
    setState(() => _qty[item.id] = next);
  }

  StaffOrderDraft _buildDraft() {
    final lines = <CartLine>[];

    for (final item in widget.menu) {
      final quantity = _qty[item.id] ?? 0;
      if (quantity <= 0) continue;

      final selectedModifierIds =
          _selectedModifiers[item.id] ?? const <String>{};
      final selectedOptionIds = _selectedOptions[item.id] ?? const <String>{};

      lines.add(
        CartLine(
          item: item,
          quantity: quantity,
          notes: _notes[item.id]?.text.trim() ?? '',
          modifiers: item.modifiers
              .where((modifier) => selectedModifierIds.contains(modifier.id))
              .take(1)
              .toList(),
          options: item.options
              .where((option) => selectedOptionIds.contains(option.id))
              .toList(),
        ),
      );
    }

    return StaffOrderDraft(lines: lines, customerName: _customer.text.trim());
  }

  MenuItem? _firstMissingRequiredModifier() {
    for (final item in widget.menu) {
      if ((_qty[item.id] ?? 0) <= 0 || item.modifiers.isEmpty) continue;
      final selected = _selectedModifiers[item.id] ?? const <String>{};
      if (selected.isEmpty) return item;
    }
    return null;
  }

  void _finish() {
    if (_totalQuantity == 0) return;

    final missingModifier = _firstMissingRequiredModifier();
    if (missingModifier != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Select a modifier for ${missingModifier.name} before creating the order.',
          ),
        ),
      );
      return;
    }

    Navigator.of(context).pop(_buildDraft());
  }

  @override
  Widget build(BuildContext context) {
    final desktop = MediaQuery.sizeOf(context).width >= 980;
    final filtered = _filteredMenu;

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Back',
          onPressed: () => Navigator.of(context).maybePop(),
          icon: const Icon(Icons.arrow_back),
        ),
        title: Text(widget.title),
      ),
      bottomNavigationBar: desktop
          ? null
          : _MobileOrderBar(
              quantity: _totalQuantity,
              subtotal: _subtotal,
              onCreate: _totalQuantity == 0 ? null : _finish,
            ),
      body: SafeArea(
        top: false,
        child: Row(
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
                        _StaffOrderHero(
                          title: widget.askCustomerName
                              ? 'Build a takeaway order'
                              : 'Build a dine-in order',
                          subtitle: widget.askCustomerName
                              ? 'Search the live menu, add items and send the order to Kitchen.'
                              : 'Search the live menu, customize items and send the order to Kitchen.',
                        ),
                        if (widget.askCustomerName) ...[
                          const SizedBox(height: 16),
                          TextField(
                            controller: _customer,
                            decoration: const InputDecoration(
                              prefixIcon: Icon(Icons.person_outline),
                              labelText: 'Customer name (optional)',
                              hintText: 'Enter customer name',
                            ),
                          ),
                        ],
                        const SizedBox(height: 16),
                        TextField(
                          controller: _search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            labelText: 'Search menu',
                            hintText: 'Search dishes, drinks or descriptions',
                            suffixIcon: _search.text.isEmpty
                                ? null
                                : IconButton(
                                    tooltip: 'Clear search',
                                    onPressed: () {
                                      _search.clear();
                                      setState(() {});
                                    },
                                    icon: const Icon(Icons.clear),
                                  ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        _CategoryScroller(
                          categories: widget.categories,
                          selectedId: _categoryId,
                          onSelected: (id) => setState(() => _categoryId = id),
                        ),
                        const SizedBox(height: 18),
                        Text(
                          _categoryId == null
                              ? 'Available now'
                              : _categoryName(_categoryId!),
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                        const SizedBox(height: 12),
                        if (_availableMenu.isEmpty)
                          const _MenuMessage(
                            icon: Icons.restaurant_menu_outlined,
                            message: 'No available menu items.',
                          )
                        else if (filtered.isEmpty)
                          const _MenuMessage(
                            icon: Icons.search_off_outlined,
                            message: 'No menu items match your search.',
                          )
                        else
                          ResponsiveGrid(
                            minItemWidth: context.isCompact ? 320 : 278,
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              for (final item in filtered)
                                _StaffMenuCard(
                                  item: item,
                                  categoryName: _categoryName(item.categoryId),
                                  quantity: _qty[item.id] ?? 0,
                                  selectedModifierIds: _modifierSelection(
                                    item.id,
                                  ),
                                  selectedOptionIds: _optionSelection(item.id),
                                  noteController: _noteController(item.id),
                                  onQuantityChanged: (value) =>
                                      _setQuantity(item, value),
                                  onModifierChanged: (modifierId, selected) {
                                    setState(() {
                                      final selection = _modifierSelection(
                                        item.id,
                                      );
                                      selection.clear();
                                      if (selected) {
                                        selection.add(modifierId);
                                      }
                                    });
                                  },
                                  onOptionChanged: (optionId, selected) {
                                    setState(() {
                                      _applyGroupedOptionSelection(
                                        item.options,
                                        _optionSelection(item.id),
                                        optionId,
                                        selected,
                                      );
                                    });
                                  },
                                ),
                            ],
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
                width: 340,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surface,
                    border: Border(
                      left: BorderSide(
                        color: Theme.of(context).colorScheme.outlineVariant,
                      ),
                    ),
                  ),
                  child: _DesktopOrderPanel(
                    menu: widget.menu,
                    quantities: _qty,
                    selectedModifiers: _selectedModifiers,
                    selectedOptions: _selectedOptions,
                    subtotal: _subtotal,
                    totalQuantity: _totalQuantity,
                    onCreate: _totalQuantity == 0 ? null : _finish,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _StaffOrderHero extends StatelessWidget {
  const _StaffOrderHero({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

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
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(15),
            ),
            child: Icon(Icons.point_of_sale_outlined, color: scheme.onPrimary),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: scheme.onPrimaryContainer,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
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

class _GroupedOptionSelector extends StatelessWidget {
  const _GroupedOptionSelector({
    required this.options,
    required this.selectedIds,
    required this.onChanged,
  });

  final List<MenuOption> options;
  final Set<String> selectedIds;
  final void Function(String optionId, bool selected) onChanged;

  @override
  Widget build(BuildContext context) {
    final grouped = <String, List<MenuOption>>{};
    final ungrouped = <MenuOption>[];

    for (final option in options) {
      final group = option.group.trim();
      if (group.isEmpty) {
        ungrouped.add(option);
      } else {
        grouped.putIfAbsent(group, () => <MenuOption>[]).add(option);
      }
    }

    Widget optionLabel(MenuOption option) => Text(
      option.priceDeltaCents == 0
          ? option.name
          : '${option.name} (+${formatMoney(option.priceDeltaCents)})',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final entry in grouped.entries) ...[
          Text(
            entry.key,
            style: Theme.of(
              context,
            ).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final option in entry.value)
                ChoiceChip(
                  selected: selectedIds.contains(option.id),
                  onSelected: (selected) => onChanged(option.id, selected),
                  label: optionLabel(option),
                ),
            ],
          ),
          const SizedBox(height: 10),
        ],
        if (ungrouped.isNotEmpty) ...[
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final option in ungrouped)
                FilterChip(
                  selected: selectedIds.contains(option.id),
                  onSelected: (selected) => onChanged(option.id, selected),
                  label: optionLabel(option),
                ),
            ],
          ),
        ],
      ],
    );
  }
}

class _StaffMenuCard extends StatelessWidget {
  const _StaffMenuCard({
    required this.item,
    required this.categoryName,
    required this.quantity,
    required this.selectedModifierIds,
    required this.selectedOptionIds,
    required this.noteController,
    required this.onQuantityChanged,
    required this.onModifierChanged,
    required this.onOptionChanged,
    this.showKitchenNote = true,
    this.showModifiers = true,
    this.forceHorizontal = false,
  });

  final MenuItem item;
  final String categoryName;
  final int quantity;
  final Set<String> selectedModifierIds;
  final Set<String> selectedOptionIds;
  final TextEditingController noteController;
  final ValueChanged<int> onQuantityChanged;
  final bool showKitchenNote;
  final bool showModifiers;
  final bool forceHorizontal;
  final void Function(String modifierId, bool selected) onModifierChanged;
  final void Function(String optionId, bool selected) onOptionChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = forceHorizontal || constraints.maxWidth < 500;
          final mediaWidth = (constraints.maxWidth * 0.38)
              .clamp(120.0, 168.0)
              .toDouble();
          final media = _ItemImage(item: item);

          final content = Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              mainAxisSize: MainAxisSize.max,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: [
                Text(item.name, style: Theme.of(context).textTheme.titleMedium),
                Text(
                  item.code,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                Text(
                  formatMoney(item.priceCents),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (quantity == 0)
                  FilledButton.icon(
                    onPressed: () => onQuantityChanged(1),
                    icon: const Icon(Icons.add_shopping_cart, size: 19),
                    label: const Text('Add'),
                  )
                else ...[
                  Container(
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Decrease quantity',
                          onPressed: () => onQuantityChanged(quantity - 1),
                          icon: const Icon(Icons.remove),
                        ),
                        Expanded(
                          child: Text(
                            '$quantity selected',
                            textAlign: TextAlign.center,
                            style: const TextStyle(fontWeight: FontWeight.w700),
                          ),
                        ),
                        IconButton(
                          tooltip: 'Increase quantity',
                          onPressed:
                              quantity >= AppConstants.maxCustomerQuantity
                              ? null
                              : () => onQuantityChanged(quantity + 1),
                          icon: const Icon(Icons.add),
                        ),
                      ],
                    ),
                  ),
                  if (showModifiers && item.modifiers.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          'Modifier',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Required',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: scheme.error,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      selectedModifierIds.isEmpty
                          ? 'Select one modifier before saving this order.'
                          : 'One modifier selected.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: selectedModifierIds.isEmpty
                            ? scheme.error
                            : scheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final modifier in item.modifiers)
                          ChoiceChip(
                            selected: selectedModifierIds.contains(modifier.id),
                            onSelected: (selected) =>
                                onModifierChanged(modifier.id, selected),
                            label: Text(
                              modifier.priceDeltaCents == 0
                                  ? modifier.name
                                  : '${modifier.name} (+${formatMoney(modifier.priceDeltaCents)})',
                            ),
                          ),
                      ],
                    ),
                  ],
                  if (showModifiers && item.options.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Text(
                          'Options',
                          style: Theme.of(context).textTheme.labelLarge,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Optional',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: scheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Choose one per group if needed; different groups can be combined.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    _GroupedOptionSelector(
                      options: item.options,
                      selectedIds: selectedOptionIds,
                      onChanged: onOptionChanged,
                    ),
                  ],
                  if (showKitchenNote) ...[
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteController,
                      minLines: 1,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.edit_note_outlined),
                        labelText: 'Kitchen note',
                        hintText: 'Optional request',
                        isDense: true,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          );

          if (horizontal) {
            return SizedBox(
              height: 220,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(width: mediaWidth, child: media),
                  Expanded(child: content),
                ],
              ),
            );
          }

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(height: 220, child: media),
              content,
            ],
          );
        },
      ),
    );
  }
}

class _ItemImage extends StatefulWidget {
  const _ItemImage({required this.item});

  final MenuItem item;

  @override
  State<_ItemImage> createState() => _ItemImageState();
}

class _ItemImageState extends State<_ItemImage> {
  late Future<String?> _imageUrlFuture;

  @override
  void initState() {
    super.initState();
    _imageUrlFuture = _resolveImageUrl();
  }

  @override
  void didUpdateWidget(covariant _ItemImage oldWidget) {
    super.didUpdateWidget(oldWidget);

    if (oldWidget.item.imageUrl != widget.item.imageUrl ||
        oldWidget.item.imagePath != widget.item.imagePath) {
      _imageUrlFuture = _resolveImageUrl();
    }
  }

  Future<String?> _resolveImageUrl() async {
    final imagePath = widget.item.imagePath?.trim();

    if (imagePath != null && imagePath.isNotEmpty) {
      try {
        return await FirebaseStorage.instance.ref(imagePath).getDownloadURL();
      } on FirebaseException {
        // Handle the exception if needed
      }
    }

    final imageUrl = widget.item.imageUrl?.trim();
    return imageUrl == null || imageUrl.isEmpty ? null : imageUrl;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    Widget placeholder({bool broken = false}) {
      return Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(
          broken ? Icons.broken_image_outlined : Icons.restaurant_menu,
          size: 42,
          color: scheme.onSurfaceVariant,
        ),
      );
    }

    return FutureBuilder<String?>(
      future: _imageUrlFuture,
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return Container(
            color: scheme.surfaceContainerHighest,
            alignment: Alignment.center,
            child: const SizedBox.square(
              dimension: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
          );
        }

        final url = snapshot.data;

        if (url == null || url.isEmpty) {
          return placeholder();
        }

        return Image.network(
          url,
          fit: BoxFit.cover,
          gaplessPlayback: true,
          webHtmlElementStrategy: WebHtmlElementStrategy.fallback,
          errorBuilder: (_, _, _) => placeholder(broken: true),
        );
      },
    );
  }
}

class _DesktopOrderPanel extends StatelessWidget {
  const _DesktopOrderPanel({
    required this.menu,
    required this.quantities,
    required this.selectedModifiers,
    required this.selectedOptions,
    required this.subtotal,
    required this.totalQuantity,
    required this.onCreate,
  });

  final List<MenuItem> menu;
  final Map<String, int> quantities;
  final Map<String, Set<String>> selectedModifiers;
  final Map<String, Set<String>> selectedOptions;
  final int subtotal;
  final int totalQuantity;
  final VoidCallback? onCreate;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectedItems = menu
        .where((item) => (quantities[item.id] ?? 0) > 0)
        .toList();

    return Padding(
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
                      'Current Order',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    Text(
                      '$totalQuantity item(s)',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          Expanded(
            child: selectedItems.isEmpty
                ? Center(
                    child: Text(
                      'No items selected.\nChoose something from the menu.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    itemCount: selectedItems.length,
                    separatorBuilder: (_, _) => const Divider(height: 22),
                    itemBuilder: (context, index) {
                      final item = selectedItems[index];
                      final quantity = quantities[item.id] ?? 0;
                      final modifierIds =
                          selectedModifiers[item.id] ?? const <String>{};
                      final optionIds =
                          selectedOptions[item.id] ?? const <String>{};
                      final modifiers = item.modifiers
                          .where(
                            (modifier) => modifierIds.contains(modifier.id),
                          )
                          .take(1)
                          .toList();
                      final options = item.options
                          .where((option) => optionIds.contains(option.id))
                          .toList();
                      final unitPrice =
                          item.priceCents +
                          modifiers.fold<int>(
                            0,
                            (sum, modifier) => sum + modifier.priceDeltaCents,
                          ) +
                          options.fold<int>(
                            0,
                            (sum, option) => sum + option.priceDeltaCents,
                          );

                      return Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 34,
                            height: 34,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: scheme.secondaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text('$quantity×'),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.name,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (modifiers.isNotEmpty || options.isNotEmpty)
                                  Text(
                                    [
                                      ...modifiers.map((m) => m.name),
                                      ...options.map((o) => o.name),
                                    ].join(', '),
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: Theme.of(context).textTheme.bodySmall
                                        ?.copyWith(
                                          color: scheme.onSurfaceVariant,
                                        ),
                                  ),
                                const SizedBox(height: 2),
                                Text(
                                  formatMoney(unitPrice * quantity),
                                  style: Theme.of(context).textTheme.labelLarge,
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
            onPressed: onCreate,
            icon: const Icon(Icons.send_outlined),
            label: const Text('Create Order'),
          ),
        ],
      ),
    );
  }
}

class _MobileOrderBar extends StatelessWidget {
  const _MobileOrderBar({
    required this.quantity,
    required this.subtotal,
    required this.onCreate,
  });

  final int quantity;
  final int subtotal;
  final VoidCallback? onCreate;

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
            onPressed: onCreate,
            child: Row(
              children: [
                Badge(
                  isLabelVisible: quantity > 0,
                  label: Text('$quantity'),
                  child: const Icon(Icons.shopping_cart_outlined),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(quantity == 0 ? 'Select items' : 'Create Order'),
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
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 36),
        child: Column(
          children: [
            Icon(icon, size: 40, color: scheme.onSurfaceVariant),
            const SizedBox(height: 10),
            Text(
              message,
              textAlign: TextAlign.center,
              style: TextStyle(color: scheme.onSurfaceVariant),
            ),
          ],
        ),
      ),
    );
  }
}

class _ItemCustomizationResult {
  const _ItemCustomizationResult({
    required this.note,
    required this.modifierIds,
    required this.optionIds,
  });

  final String note;
  final Set<String> modifierIds;
  final Set<String> optionIds;
}

enum StaffOrderMode { dineIn, takeaway }

class StaffMixedOrderDraft {
  const StaffMixedOrderDraft({
    required this.dineInLines,
    required this.takeawayLines,
    this.customerName = '',
  });

  final List<CartLine> dineInLines;
  final List<CartLine> takeawayLines;
  final String customerName;

  bool get hasDineIn => dineInLines.isNotEmpty;
  bool get hasTakeaway => takeawayLines.isNotEmpty;
  bool get isMixed => hasDineIn && hasTakeaway;
}

class EmbeddedStaffOrderBuilder extends StatefulWidget {
  const EmbeddedStaffOrderBuilder({
    super.key,
    required this.menu,
    required this.categories,
    required this.settings,
    required this.onSubmit,
    this.customers = const <CustomerRecord>[],
    this.initialCustomerName = '',
    this.enabled = true,
    this.dineInEnabled = true,
    this.savedOrderCount = 0,
    this.savedOrdersContent,
    this.savedBillContent,
    this.checkoutEnabled = false,
    this.checkoutMessage,
    this.onCheckout,
  });

  final List<MenuItem> menu;
  final List<MenuCategory> categories;
  final RestaurantSettings settings;
  final List<CustomerRecord> customers;
  final String initialCustomerName;
  final bool enabled;
  final bool dineInEnabled;

  final int savedOrderCount;
  final Widget? savedOrdersContent;
  final Widget? savedBillContent;

  final bool checkoutEnabled;
  final String? checkoutMessage;
  final VoidCallback? onCheckout;

  final Future<void> Function(StaffMixedOrderDraft draft) onSubmit;

  @override
  State<EmbeddedStaffOrderBuilder> createState() =>
      _EmbeddedStaffOrderBuilderState();
}

class _EmbeddedStaffOrderBuilderState extends State<EmbeddedStaffOrderBuilder> {
  final _search = TextEditingController();
  late final TextEditingController _customer;
  final Map<String, int> _qty = {};
  final Map<String, TextEditingController> _notes = {};
  final Map<String, Set<String>> _selectedModifiers = {};
  final Map<String, Set<String>> _selectedOptions = {};
  final Map<String, StaffOrderMode> _fulfilment = {};

  String? _categoryId;
  bool _submitting = false;
  bool _summaryExpanded = false;

  @override
  void initState() {
    super.initState();
    _customer = TextEditingController(text: widget.initialCustomerName);
  }

  @override
  void didUpdateWidget(covariant EmbeddedStaffOrderBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_customer.text.trim().isEmpty &&
        widget.initialCustomerName != oldWidget.initialCustomerName &&
        widget.initialCustomerName.trim().isNotEmpty) {
      _customer.text = widget.initialCustomerName;
    }
  }

  @override
  void dispose() {
    _search.dispose();
    _customer.dispose();
    for (final controller in _notes.values) {
      controller.dispose();
    }
    super.dispose();
  }

  List<MenuItem> get _availableMenu =>
      widget.menu.where((item) => item.available).toList();

  List<MenuItem> get _filteredMenu {
    final query = _search.text.trim().toLowerCase();
    return _availableMenu.where((item) {
      final categoryMatches =
          _categoryId == null || item.categoryId == _categoryId;
      final queryMatches =
          query.isEmpty ||
          item.name.toLowerCase().contains(query) ||
          item.description.toLowerCase().contains(query) ||
          _categoryName(item.categoryId).toLowerCase().contains(query);
      return categoryMatches && queryMatches;
    }).toList();
  }

  int get _totalQuantity =>
      _qty.values.fold<int>(0, (sum, quantity) => sum + quantity);

  StaffOrderMode _modeFor(String itemId) =>
      _fulfilment[itemId] ??
      (widget.dineInEnabled ? StaffOrderMode.dineIn : StaffOrderMode.takeaway);

  int _lineSubtotal(MenuItem item) {
    final quantity = _qty[item.id] ?? 0;
    if (quantity <= 0) return 0;

    final selectedModifierIds = _selectedModifiers[item.id] ?? const <String>{};
    final selectedOptionIds = _selectedOptions[item.id] ?? const <String>{};

    final modifierDelta = item.modifiers
        .where((modifier) => selectedModifierIds.contains(modifier.id))
        .take(1)
        .fold<int>(0, (sum, modifier) => sum + modifier.priceDeltaCents);

    final optionDelta = item.options
        .where((option) => selectedOptionIds.contains(option.id))
        .fold<int>(0, (sum, option) => sum + option.priceDeltaCents);

    return (item.priceCents + modifierDelta + optionDelta) * quantity;
  }

  int _subtotalFor(StaffOrderMode mode) {
    var total = 0;
    for (final item in widget.menu) {
      if ((_qty[item.id] ?? 0) <= 0 || _modeFor(item.id) != mode) continue;
      total += _lineSubtotal(item);
    }
    return total;
  }

  BillingSnapshot _billingFor(StaffOrderMode mode) {
    return const BillingService().calculate(
      subtotalCents: _subtotalFor(mode),
      settings: widget.settings,
      takeaway: mode == StaffOrderMode.takeaway,
    );
  }

  String _categoryName(String categoryId) {
    for (final category in widget.categories) {
      if (category.id == categoryId) return category.name;
    }
    return 'Other';
  }

  TextEditingController _noteController(String itemId) =>
      _notes.putIfAbsent(itemId, TextEditingController.new);

  Future<bool> _editKitchenNote(MenuItem item) async {
    final existingNote = _noteController(item.id);
    final noteController = TextEditingController(text: existingNote.text);
    final originalModifierIds = Set<String>.from(_modifierSelection(item.id));
    final selectedModifierIds = Set<String>.from(originalModifierIds);
    final originalOptionIds = Set<String>.from(_optionSelection(item.id));
    final selectedOptionIds = Set<String>.from(originalOptionIds);

    final result = await showDialog<_ItemCustomizationResult>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final hasRequiredModifier =
              item.modifiers.isEmpty || selectedModifierIds.isNotEmpty;
          final canSave = hasRequiredModifier;
          return AlertDialog(
            scrollable: true,
            title: Text('Edit ${item.name}'),
            content: SizedBox(
              width: 420,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (item.modifiers.isNotEmpty) ...[
                    Row(
                      children: [
                        Text(
                          'Modifier',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Required',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(context).colorScheme.error,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      selectedModifierIds.isEmpty
                          ? 'Select one modifier to continue.'
                          : 'One modifier selected.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: selectedModifierIds.isEmpty
                            ? Theme.of(context).colorScheme.error
                            : Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final modifier in item.modifiers)
                          ChoiceChip(
                            selected: selectedModifierIds.contains(modifier.id),
                            onSelected: (selected) {
                              setDialogState(() {
                                selectedModifierIds.clear();
                                if (selected) {
                                  selectedModifierIds.add(modifier.id);
                                }
                              });
                            },
                            label: Text(
                              modifier.priceDeltaCents == 0
                                  ? modifier.name
                                  : '${modifier.name} (+${formatMoney(modifier.priceDeltaCents)})',
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 18),
                  ],
                  if (item.options.isNotEmpty) ...[
                    Row(
                      children: [
                        Text(
                          'Options',
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Optional',
                          style: Theme.of(context).textTheme.labelSmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    _GroupedOptionSelector(
                      options: item.options,
                      selectedIds: selectedOptionIds,
                      onChanged: (optionId, selected) {
                        setDialogState(() {
                          _applyGroupedOptionSelection(
                            item.options,
                            selectedOptionIds,
                            optionId,
                            selected,
                          );
                        });
                      },
                    ),
                    const SizedBox(height: 18),
                  ],
                  TextField(
                    controller: noteController,
                    autofocus: item.modifiers.isEmpty && item.options.isEmpty,
                    minLines: 2,
                    maxLines: 5,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.edit_note_outlined),
                      labelText: 'Kitchen note',
                      hintText: 'Optional request for the kitchen',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: canSave
                    ? () => Navigator.pop(
                        dialogContext,
                        _ItemCustomizationResult(
                          note: noteController.text.trim(),
                          modifierIds: Set<String>.from(selectedModifierIds),
                          optionIds: Set<String>.from(selectedOptionIds),
                        ),
                      )
                    : null,
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    noteController.dispose();

    if (result == null || !mounted) return false;

    setState(() {
      existingNote.text = result.note;
      final modifierSelection = _modifierSelection(item.id);
      modifierSelection
        ..clear()
        ..addAll(result.modifierIds);

      final optionSelection = _optionSelection(item.id);
      optionSelection
        ..clear()
        ..addAll(result.optionIds);
    });
    return true;
  }

  Future<void> _editCustomer() async {
    final initialCustomer = _customer.text.trim();
    final searchController = TextEditingController();

    final result = await showDialog<String>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final query = searchController.text.trim().toLowerCase();
          final filtered = widget.customers.where((customer) {
            if (query.isEmpty) return true;
            return customer.name.toLowerCase().contains(query) ||
                customer.phone.toLowerCase().contains(query) ||
                customer.email.toLowerCase().contains(query);
          }).toList();

          String customerSubtitle(CustomerRecord customer) {
            final parts = <String>[];
            if (customer.phone.trim().isNotEmpty) {
              parts.add(customer.phone.trim());
            }
            if (customer.email.trim().isNotEmpty) {
              parts.add(customer.email.trim());
            }
            if (customer.birthday != null) {
              final birthday = customer.birthday!;
              parts.add(
                '${birthday.day.toString().padLeft(2, '0')}/'
                '${birthday.month.toString().padLeft(2, '0')}/${birthday.year}',
              );
            }
            if (parts.isEmpty) return 'Saved customer';
            return parts.join(' • ');
          }

          return AlertDialog(
            title: Text(
              initialCustomer.isEmpty ? 'Add Customer' : 'Change Customer',
            ),
            content: SizedBox(
              width: 520,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: searchController,
                    autofocus: true,
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      labelText: 'Search customers',
                      hintText: 'Name, phone or email',
                    ),
                    onChanged: (_) => setDialogState(() {}),
                  ),
                  const SizedBox(height: 12),
                  if (widget.customers.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'No saved customer records yet. Add customers from the Customers screen first.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else if (filtered.isEmpty)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 20),
                      child: Text(
                        'No customer matches this search.',
                        textAlign: TextAlign.center,
                      ),
                    )
                  else
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 360),
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: filtered.length,
                        separatorBuilder: (_, _) => const Divider(height: 1),
                        itemBuilder: (context, index) {
                          final customer = filtered[index];
                          final selected =
                              initialCustomer.isNotEmpty &&
                              customer.name.trim() == initialCustomer;
                          return ListTile(
                            contentPadding: const EdgeInsets.symmetric(
                              horizontal: 4,
                              vertical: 2,
                            ),
                            leading: CircleAvatar(
                              child: Text(
                                customer.name.trim().isEmpty
                                    ? '?'
                                    : customer.name.trim()[0].toUpperCase(),
                              ),
                            ),
                            title: Text(
                              customer.name.trim().isEmpty
                                  ? 'Unnamed customer'
                                  : customer.name.trim(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            subtitle: Text(
                              customerSubtitle(customer),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: selected
                                ? const Icon(Icons.check_circle_outline)
                                : const Icon(Icons.chevron_right),
                            onTap: () => Navigator.pop(
                              dialogContext,
                              customer.name.trim(),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
            actions: [
              if (initialCustomer.isNotEmpty)
                TextButton.icon(
                  onPressed: () => Navigator.pop(dialogContext, ''),
                  icon: const Icon(Icons.person_remove_outlined),
                  label: const Text('Remove'),
                ),
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );

    searchController.dispose();

    if (result == null || !mounted) return;

    setState(() {
      _customer.text = result;
    });
  }

  Set<String> _modifierSelection(String itemId) =>
      _selectedModifiers.putIfAbsent(itemId, () => <String>{});

  Set<String> _optionSelection(String itemId) =>
      _selectedOptions.putIfAbsent(itemId, () => <String>{});

  void _setQuantity(MenuItem item, int value) {
    final next = value.clamp(0, AppConstants.maxCustomerQuantity).toInt();
    setState(() {
      _qty[item.id] = next;
      if (next > 0) {
        _fulfilment.putIfAbsent(
          item.id,
          () => widget.dineInEnabled
              ? StaffOrderMode.dineIn
              : StaffOrderMode.takeaway,
        );
      } else {
        _fulfilment.remove(item.id);
      }
    });
  }

  Future<void> _handleQuantityChanged(MenuItem item, int value) async {
    final previous = _qty[item.id] ?? 0;
    final next = value.clamp(0, AppConstants.maxCustomerQuantity).toInt();

    _setQuantity(item, next);

    final firstSelection = previous == 0 && next > 0;
    final needsCustomization =
        item.modifiers.isNotEmpty || item.options.isNotEmpty;

    if (firstSelection && needsCustomization && mounted) {
      final saved = await _editKitchenNote(item);
      final stillMissingRequiredModifier =
          item.modifiers.isNotEmpty && _modifierSelection(item.id).isEmpty;

      if (!saved && stillMissingRequiredModifier && mounted) {
        _setQuantity(item, 0);
      }
    }
  }

  CartLine _buildLine(MenuItem item) {
    final selectedModifierIds = _selectedModifiers[item.id] ?? const <String>{};
    final selectedOptionIds = _selectedOptions[item.id] ?? const <String>{};

    return CartLine(
      item: item,
      quantity: _qty[item.id] ?? 0,
      notes: _notes[item.id]?.text.trim() ?? '',
      modifiers: item.modifiers
          .where((modifier) => selectedModifierIds.contains(modifier.id))
          .take(1)
          .toList(),
      options: item.options
          .where((option) => selectedOptionIds.contains(option.id))
          .toList(),
    );
  }

  StaffMixedOrderDraft _buildDraft() {
    final dineInLines = <CartLine>[];
    final takeawayLines = <CartLine>[];

    for (final item in widget.menu) {
      final quantity = _qty[item.id] ?? 0;
      if (quantity <= 0) continue;

      final line = _buildLine(item);
      if (_modeFor(item.id) == StaffOrderMode.takeaway) {
        takeawayLines.add(line);
      } else {
        dineInLines.add(line);
      }
    }

    return StaffMixedOrderDraft(
      dineInLines: dineInLines,
      takeawayLines: takeawayLines,
      customerName: _customer.text.trim(),
    );
  }

  MenuItem? _firstMissingRequiredModifier() {
    for (final item in widget.menu) {
      if ((_qty[item.id] ?? 0) <= 0 || item.modifiers.isEmpty) continue;
      final selected = _selectedModifiers[item.id] ?? const <String>{};
      if (selected.isEmpty) return item;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_submitting || _totalQuantity == 0 || !widget.enabled) return;

    final missingModifier = _firstMissingRequiredModifier();
    if (missingModifier != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Select a modifier for ${missingModifier.name} before saving the order.',
          ),
        ),
      );
      return;
    }

    final draft = _buildDraft();
    if (draft.hasDineIn && !widget.dineInEnabled) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This table is unavailable for dine-in. Change those items to takeaway first.',
          ),
        ),
      );
      return;
    }

    setState(() => _submitting = true);

    try {
      await widget.onSubmit(draft);

      if (!mounted) return;

      for (final controller in _notes.values) {
        controller.clear();
      }

      setState(() {
        _qty.clear();
        _selectedModifiers.clear();
        _selectedOptions.clear();
        _fulfilment.clear();
        _customer.clear();
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('$e')));
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final filtered = _filteredMenu;
    final dineInBilling = _billingFor(StaffOrderMode.dineIn);
    final takeawayBilling = _billingFor(StaffOrderMode.takeaway);

    return LayoutBuilder(
      builder: (context, constraints) {
        final desktop = constraints.maxWidth >= 980;

        final menuPane = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              controller: _search,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.search),
                labelText: 'Search menu',
                hintText: 'Search dishes, drinks or descriptions',
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        tooltip: 'Clear search',
                        onPressed: () {
                          _search.clear();
                          setState(() {});
                        },
                        icon: const Icon(Icons.clear),
                      ),
              ),
            ),
            const SizedBox(height: 12),
            _CategoryScroller(
              categories: widget.categories,
              selectedId: _categoryId,
              onSelected: (id) => setState(() => _categoryId = id),
            ),
            const SizedBox(height: 16),
            if (_availableMenu.isEmpty)
              const _MenuMessage(
                icon: Icons.restaurant_menu_outlined,
                message: 'No available menu items.',
              )
            else if (filtered.isEmpty)
              const _MenuMessage(
                icon: Icons.search_off_outlined,
                message: 'No menu items match your search.',
              )
            else
              LayoutBuilder(
                builder: (context, gridConstraints) {
                  const spacing = 12.0;
                  final columnCount = gridConstraints.maxWidth < 760 ? 1 : 2;
                  final itemWidth =
                      (gridConstraints.maxWidth -
                          ((columnCount - 1) * spacing)) /
                      columnCount;

                  return Wrap(
                    spacing: spacing,
                    runSpacing: spacing,
                    children: [
                      for (final item in filtered)
                        SizedBox(
                          width: itemWidth,
                          child: _StaffMenuCard(
                            item: item,
                            categoryName: _categoryName(item.categoryId),
                            quantity: _qty[item.id] ?? 0,
                            selectedModifierIds: _modifierSelection(item.id),
                            selectedOptionIds: _optionSelection(item.id),
                            noteController: _noteController(item.id),
                            showKitchenNote: false,
                            showModifiers: false,
                            forceHorizontal: true,
                            onQuantityChanged: (value) {
                              _handleQuantityChanged(item, value);
                            },
                            onModifierChanged: (modifierId, selected) {
                              setState(() {
                                final selection = _modifierSelection(item.id);
                                selection.clear();
                                if (selected) {
                                  selection.add(modifierId);
                                }
                              });
                            },
                            onOptionChanged: (optionId, selected) {
                              setState(() {
                                _applyGroupedOptionSelection(
                                  item.options,
                                  _optionSelection(item.id),
                                  optionId,
                                  selected,
                                );
                              });
                            },
                          ),
                        ),
                    ],
                  );
                },
              ),
          ],
        );

        final summary = _EmbeddedOrderSummary(
          menu: widget.menu,
          quantities: _qty,
          selectedModifiers: _selectedModifiers,
          selectedOptions: _selectedOptions,
          notes: _notes,
          fulfilment: _fulfilment,
          dineInBilling: dineInBilling,
          takeawayBilling: takeawayBilling,
          totalQuantity: _totalQuantity,
          customerName: _customer.text.trim(),
          enabled: widget.enabled,
          dineInEnabled: widget.dineInEnabled,
          submitting: _submitting,
          savedOrderCount: widget.savedOrderCount,
          savedOrdersContent: widget.savedOrdersContent,
          savedBillContent: widget.savedBillContent,
          checkoutEnabled: widget.checkoutEnabled,
          checkoutMessage: widget.checkoutMessage,
          onCheckout: widget.onCheckout,
          expanded: desktop || _summaryExpanded,
          onToggleExpanded: desktop
              ? null
              : () => setState(() => _summaryExpanded = !_summaryExpanded),
          onEditCustomer: _editCustomer,
          onEditNote: _editKitchenNote,
          onDeleteItem: (item) {
            setState(() {
              _qty.remove(item.id);
              _selectedModifiers.remove(item.id);
              _selectedOptions.remove(item.id);
              _fulfilment.remove(item.id);

              final noteController = _notes.remove(item.id);
              noteController?.dispose();
            });
          },
          onFulfilmentChanged: (itemId, mode) {
            setState(() => _fulfilment[itemId] = mode);
          },
          onSubmit: _submit,
        );

        if (desktop) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: menuPane),
              const SizedBox(width: 14),
              SizedBox(width: 420, child: summary),
            ],
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [summary, const SizedBox(height: 14), menuPane],
        );
      },
    );
  }
}

class _EmbeddedOrderSummary extends StatelessWidget {
  const _EmbeddedOrderSummary({
    required this.menu,
    required this.quantities,
    required this.selectedModifiers,
    required this.selectedOptions,
    required this.notes,
    required this.fulfilment,
    required this.dineInBilling,
    required this.takeawayBilling,
    required this.totalQuantity,
    required this.customerName,
    required this.enabled,
    required this.dineInEnabled,
    required this.submitting,
    required this.savedOrderCount,
    required this.savedOrdersContent,
    required this.savedBillContent,
    required this.checkoutEnabled,
    required this.checkoutMessage,
    required this.onCheckout,
    required this.expanded,
    required this.onToggleExpanded,
    required this.onEditCustomer,
    required this.onEditNote,
    required this.onDeleteItem,
    required this.onFulfilmentChanged,
    required this.onSubmit,
  });

  final List<MenuItem> menu;
  final Map<String, int> quantities;
  final Map<String, Set<String>> selectedModifiers;
  final Map<String, Set<String>> selectedOptions;
  final Map<String, TextEditingController> notes;
  final Map<String, StaffOrderMode> fulfilment;
  final BillingSnapshot dineInBilling;
  final BillingSnapshot takeawayBilling;
  final int totalQuantity;
  final String customerName;
  final bool enabled;
  final bool dineInEnabled;
  final bool submitting;
  final int savedOrderCount;
  final Widget? savedOrdersContent;
  final Widget? savedBillContent;
  final bool checkoutEnabled;
  final String? checkoutMessage;
  final VoidCallback? onCheckout;
  final bool expanded;
  final VoidCallback? onToggleExpanded;
  final VoidCallback onEditCustomer;
  final ValueChanged<MenuItem> onEditNote;
  final ValueChanged<MenuItem> onDeleteItem;
  final void Function(String itemId, StaffOrderMode mode) onFulfilmentChanged;
  final VoidCallback onSubmit;

  StaffOrderMode _modeFor(String itemId) =>
      fulfilment[itemId] ??
      (dineInEnabled ? StaffOrderMode.dineIn : StaffOrderMode.takeaway);

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final selectedItems = menu
        .where((item) => (quantities[item.id] ?? 0) > 0)
        .toList();

    final hasDineIn = selectedItems.any(
      (item) => _modeFor(item.id) == StaffOrderMode.dineIn,
    );

    final hasInvalidDineIn = hasDineIn && !dineInEnabled;
    final saveEnabled =
        enabled && !submitting && totalQuantity > 0 && !hasInvalidDineIn;

    final canCheckoutNow =
        enabled &&
        !submitting &&
        totalQuantity == 0 &&
        checkoutEnabled &&
        onCheckout != null;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Current Order',
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      if (!expanded)
                        Text(
                          '$totalQuantity pending · $savedOrderCount saved',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                    ],
                  ),
                ),
                TextButton.icon(
                  onPressed: onEditCustomer,
                  icon: const Icon(Icons.person_add_alt_1_outlined, size: 18),
                  label: Text(
                    customerName.isEmpty ? 'Add Customer' : 'Edit Customer',
                  ),
                ),
                if (onToggleExpanded != null)
                  IconButton(
                    tooltip: expanded
                        ? 'Minimize order details'
                        : 'View full order details',
                    onPressed: onToggleExpanded,
                    icon: Icon(
                      expanded ? Icons.expand_less : Icons.expand_more,
                    ),
                  ),
              ],
            ),
            if (expanded) ...[
              if (customerName.isNotEmpty) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Chip(
                    avatar: const Icon(Icons.person_outline, size: 17),
                    label: Text(customerName),
                    visualDensity: VisualDensity.compact,
                  ),
                ),
              ],

              if (selectedItems.isNotEmpty) ...[
                const Divider(height: 20),
                Text(
                  'Pending',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 10),
                for (final item in selectedItems) ...[
                  _EmbeddedSelectedLine(
                    item: item,
                    quantity: quantities[item.id] ?? 0,
                    selectedModifierIds:
                        selectedModifiers[item.id] ?? const <String>{},
                    selectedOptionIds:
                        selectedOptions[item.id] ?? const <String>{},
                    note: notes[item.id]?.text.trim() ?? '',
                    mode: _modeFor(item.id),
                    dineInEnabled: dineInEnabled,
                    onEditNote: () => onEditNote(item),
                    onDelete: () => onDeleteItem(item),
                    onModeChanged: (mode) => onFulfilmentChanged(item.id, mode),
                  ),
                  if (item != selectedItems.last) const Divider(height: 20),
                ],
                if (hasInvalidDineIn) ...[
                  const SizedBox(height: 10),
                  Text(
                    'This table is unavailable for dine-in. Change dine-in items to takeaway before saving.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.error,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ],

              if (savedOrdersContent != null) ...[
                const Divider(height: 30),
                savedOrdersContent!,
              ] else if (selectedItems.isEmpty) ...[
                const Divider(height: 28),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 18),
                  child: Text(
                    'Choose items from the menu to start an order.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              ],

              if (savedBillContent != null) ...[
                const Divider(height: 28),
                savedBillContent!,
              ],
            ],

            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: saveEnabled ? onSubmit : null,
                    icon: submitting
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.save_outlined),
                    label: Text(submitting ? 'Saving...' : 'Save Orders'),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: FilledButton.icon(
                    onPressed: canCheckoutNow ? onCheckout : null,
                    icon: const Icon(Icons.point_of_sale_outlined),
                    label: const Text('Checkout'),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EmbeddedSelectedLine extends StatelessWidget {
  const _EmbeddedSelectedLine({
    required this.item,
    required this.quantity,
    required this.selectedModifierIds,
    required this.selectedOptionIds,
    required this.note,
    required this.mode,
    required this.dineInEnabled,
    required this.onEditNote,
    required this.onDelete,
    required this.onModeChanged,
  });

  final MenuItem item;
  final int quantity;
  final Set<String> selectedModifierIds;
  final Set<String> selectedOptionIds;
  final String note;
  final StaffOrderMode mode;
  final bool dineInEnabled;
  final VoidCallback onEditNote;
  final VoidCallback onDelete;
  final ValueChanged<StaffOrderMode> onModeChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final modifiers = item.modifiers
        .where((modifier) => selectedModifierIds.contains(modifier.id))
        .take(1)
        .toList();
    final options = item.options
        .where((option) => selectedOptionIds.contains(option.id))
        .toList();
    final unitPrice =
        item.priceCents +
        modifiers.fold<int>(
          0,
          (sum, modifier) => sum + modifier.priceDeltaCents,
        ) +
        options.fold<int>(0, (sum, option) => sum + option.priceDeltaCents);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: scheme.secondaryContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text('$quantity×'),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.name,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (modifiers.isNotEmpty || options.isNotEmpty) ...[
                    Text(
                      [
                        ...modifiers.map((modifier) => modifier.name),
                        ...options.map((option) => option.name),
                      ].join(', '),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                  if (note.isNotEmpty) ...[
                    const SizedBox(height: 3),
                    Text(
                      note,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: scheme.onSurfaceVariant,
                        fontStyle: FontStyle.italic,
                      ),
                    ),
                  ],
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 4,
                    children: [
                      TextButton.icon(
                        onPressed: onEditNote,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                        ),
                        icon: const Icon(
                          Icons.edit_outlined,
                          size: 17,
                          color: Colors.orange,
                        ),
                        label: const Text(
                          'Edit',
                          style: TextStyle(fontSize: 13, color: Colors.orange),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: onDelete,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          visualDensity: VisualDensity.compact,
                          foregroundColor: scheme.error,
                        ),
                        icon: Icon(Icons.delete, size: 17, color: scheme.error),
                        label: Text(
                          'Delete',
                          style: TextStyle(fontSize: 13, color: scheme.error),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text(
              formatMoney(unitPrice * quantity),
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
          ],
        ),
        const SizedBox(height: 18),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            ChoiceChip(
              avatar: const Icon(Icons.table_restaurant_outlined, size: 17),
              label: const Text('Dine-in'),
              selected: mode == StaffOrderMode.dineIn,
              onSelected: !dineInEnabled
                  ? null
                  : (selected) {
                      if (selected) onModeChanged(StaffOrderMode.dineIn);
                    },
            ),
            ChoiceChip(
              avatar: const Icon(Icons.takeout_dining_outlined, size: 17),
              label: const Text('Takeaway'),
              selected: mode == StaffOrderMode.takeaway,
              onSelected: (selected) {
                if (selected) onModeChanged(StaffOrderMode.takeaway);
              },
            ),
          ],
        ),
      ],
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
