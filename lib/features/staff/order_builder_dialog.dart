import 'package:flutter/material.dart';

import '../../core/constants/app_constants.dart';
import '../../core/layout/adaptive_layout.dart';
import '../../core/utils/money.dart';
import '../../domain/models/models.dart';

class StaffOrderDraft {
  const StaffOrderDraft({required this.lines, this.customerName = ''});

  final List<CartLine> lines;
  final String customerName;
}

/// Opens the staff order builder as a full-screen page rather than a dialog.
///
/// Keeping this function means the table and takeaway screens can continue to
/// await a [StaffOrderDraft] without owning the order-builder UI state.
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

      final selectedIds = _selectedModifiers[item.id] ?? const <String>{};
      final modifiers = item.modifiers.where(
        (modifier) => selectedIds.contains(modifier.id),
      );
      final modifierDelta = modifiers.fold<int>(
        0,
        (sum, modifier) => sum + modifier.priceDeltaCents,
      );

      total += (item.priceCents + modifierDelta) * quantity;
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

  void _setQuantity(MenuItem item, int value) {
    final next = value.clamp(0, AppConstants.maxCustomerQuantity).toInt();
    setState(() => _qty[item.id] = next);
  }

  StaffOrderDraft _buildDraft() {
    final lines = <CartLine>[];

    for (final item in widget.menu) {
      final quantity = _qty[item.id] ?? 0;
      if (quantity <= 0) continue;

      final selectedIds = _selectedModifiers[item.id] ?? const <String>{};

      lines.add(
        CartLine(
          item: item,
          quantity: quantity,
          notes: _notes[item.id]?.text.trim() ?? '',
          modifiers: item.modifiers
              .where((modifier) => selectedIds.contains(modifier.id))
              .toList(),
        ),
      );
    }

    return StaffOrderDraft(lines: lines, customerName: _customer.text.trim());
  }

  void _finish() {
    if (_totalQuantity == 0) return;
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
                                  noteController: _noteController(item.id),
                                  onQuantityChanged: (value) =>
                                      _setQuantity(item, value),
                                  onModifierChanged: (modifierId, selected) {
                                    setState(() {
                                      final selection = _modifierSelection(
                                        item.id,
                                      );
                                      if (selected) {
                                        selection.add(modifierId);
                                      } else {
                                        selection.remove(modifierId);
                                      }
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

class _StaffMenuCard extends StatelessWidget {
  const _StaffMenuCard({
    required this.item,
    required this.categoryName,
    required this.quantity,
    required this.selectedModifierIds,
    required this.noteController,
    required this.onQuantityChanged,
    required this.onModifierChanged,
  });

  final MenuItem item;
  final String categoryName;
  final int quantity;
  final Set<String> selectedModifierIds;
  final TextEditingController noteController;
  final ValueChanged<int> onQuantityChanged;
  final void Function(String modifierId, bool selected) onModifierChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      clipBehavior: Clip.antiAlias,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final horizontal = constraints.maxWidth < 500;
          final media = _ItemImage(item: item);

          final content = Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(item.name, style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 3),
                Text(
                  categoryName,
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 5),
                Text(
                  item.description,
                  maxLines: quantity > 0 ? 2 : 3,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  formatMoney(item.priceCents),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 10),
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
                  if (item.modifiers.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      'Modifiers',
                      style: Theme.of(context).textTheme.labelLarge,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final modifier in item.modifiers)
                          FilterChip(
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
            ),
          );

          if (horizontal) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 116, height: 184, child: media),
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
}

class _ItemImage extends StatelessWidget {
  const _ItemImage({required this.item});

  final MenuItem item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    if (item.imageUrl == null || item.imageUrl!.isEmpty) {
      return Container(
        color: scheme.surfaceContainerHighest,
        alignment: Alignment.center,
        child: Icon(
          Icons.restaurant_menu,
          size: 42,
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
        child: Icon(
          Icons.broken_image_outlined,
          color: scheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

class _DesktopOrderPanel extends StatelessWidget {
  const _DesktopOrderPanel({
    required this.menu,
    required this.quantities,
    required this.selectedModifiers,
    required this.subtotal,
    required this.totalQuantity,
    required this.onCreate,
  });

  final List<MenuItem> menu;
  final Map<String, int> quantities;
  final Map<String, Set<String>> selectedModifiers;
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
                      final ids =
                          selectedModifiers[item.id] ?? const <String>{};
                      final modifiers = item.modifiers
                          .where((modifier) => ids.contains(modifier.id))
                          .toList();
                      final unitPrice =
                          item.priceCents +
                          modifiers.fold<int>(
                            0,
                            (sum, modifier) => sum + modifier.priceDeltaCents,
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
                                if (modifiers.isNotEmpty)
                                  Text(
                                    modifiers.map((m) => m.name).join(', '),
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
