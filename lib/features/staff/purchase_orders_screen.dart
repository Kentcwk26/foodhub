import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class PurchaseOrdersScreen extends ConsumerStatefulWidget {
  const PurchaseOrdersScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  ConsumerState<PurchaseOrdersScreen> createState() =>
      _PurchaseOrdersScreenState();
}

class _PurchaseOrdersScreenState extends ConsumerState<PurchaseOrdersScreen> {
  final search = TextEditingController();
  PurchaseOrderStatus? statusFilter;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final orders = ref.watch(purchaseOrdersProvider);
    final suppliers = ref.watch(suppliersProvider);
    final inventory = ref.watch(inventoryProvider);
    final staff = ref.watch(staffSessionProvider);

    return Scaffold(
      appBar: widget.embedded
          ? null
          : AppBar(title: const Text('Purchase Orders')),
      body: orders.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => suppliers.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (supplierItems) => inventory.when(
            loading: () => const Center(child: CircularProgressIndicator()),
            error: (e, _) => Center(child: Text('$e')),
            data: (inventoryItems) {
              final q = search.text.trim().toLowerCase();
              final filtered = items.where((order) {
                final matchesSearch =
                    q.isEmpty ||
                    order.supplierName.toLowerCase().contains(q) ||
                    order.id.toLowerCase().contains(q) ||
                    order.lines.any(
                      (line) => line.itemName.toLowerCase().contains(q),
                    );
                final matchesStatus =
                    statusFilter == null || order.status == statusFilter;
                return matchesSearch && matchesStatus;
              }).toList();

              final drafts = items
                  .where((order) => order.status == PurchaseOrderStatus.draft)
                  .length;
              final ordered = items
                  .where((order) => order.status == PurchaseOrderStatus.ordered)
                  .length;
              final received = items
                  .where(
                    (order) => order.status == PurchaseOrderStatus.received,
                  )
                  .length;

              return LayoutBuilder(
                builder: (context, constraints) {
                  final horizontalPadding = constraints.maxWidth < 600
                      ? 12.0
                      : 18.0;
                  final columns = constraints.maxWidth >= 1180
                      ? 3
                      : constraints.maxWidth >= 760
                      ? 2
                      : 1;
                  const spacing = 12.0;
                  final contentWidth =
                      constraints.maxWidth - (horizontalPadding * 2);
                  final cardWidth =
                      (contentWidth - ((columns - 1) * spacing)) / columns;

                  return SingleChildScrollView(
                    padding: EdgeInsets.fromLTRB(
                      horizontalPadding,
                      16,
                      horizontalPadding,
                      28,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _PurchaseOrderSummary(
                          total: items.length,
                          drafts: drafts,
                          ordered: ordered,
                          received: received,
                        ),
                        const SizedBox(height: 16),
                        _PurchaseOrderFilters(
                          search: search,
                          status: statusFilter,
                          onSearchChanged: () => setState(() {}),
                          onStatusChanged: (value) =>
                              setState(() => statusFilter = value),
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Purchase Orders',
                                style: Theme.of(context).textTheme.titleLarge
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                            ),
                            TextButton.icon(
                              onPressed:
                                  staff == null ||
                                      supplierItems.isEmpty ||
                                      inventoryItems.isEmpty
                                  ? null
                                  : () => _edit(
                                      context,
                                      null,
                                      supplierItems,
                                      inventoryItems,
                                      staff,
                                    ),
                              icon: const Icon(Icons.add),
                              label: const Text('Add'),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (filtered.isEmpty)
                          const _PurchaseOrderEmptyState()
                        else
                          Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (final order in filtered)
                                SizedBox(
                                  width: cardWidth,
                                  child: _PurchaseOrderCard(
                                    order: order,
                                    onEdit:
                                        order.status ==
                                                PurchaseOrderStatus.draft &&
                                            staff != null
                                        ? () => _edit(
                                            context,
                                            order,
                                            supplierItems,
                                            inventoryItems,
                                            staff,
                                          )
                                        : null,
                                    onOrdered:
                                        order.status ==
                                            PurchaseOrderStatus.draft
                                        ? () => _markOrdered(context, order)
                                        : null,
                                    onReceive:
                                        order.status ==
                                                PurchaseOrderStatus.ordered &&
                                            staff != null
                                        ? () => _receive(context, order, staff)
                                        : null,
                                    onCancel:
                                        order.status ==
                                                PurchaseOrderStatus.draft ||
                                            order.status ==
                                                PurchaseOrderStatus.ordered
                                        ? () => _cancel(context, order)
                                        : null,
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  );
                },
              );
            },
          ),
        ),
      ),
    );
  }

  Future<void> _edit(
    BuildContext context,
    PurchaseOrder? existing,
    List<Supplier> suppliers,
    List<InventoryItem> inventory,
    StaffMember staff,
  ) async {
    final result = await showDialog<PurchaseOrder>(
      context: context,
      builder: (_) => _PurchaseOrderDialog(
        existing: existing,
        suppliers: suppliers,
        inventory: inventory,
      ),
    );
    if (result == null || !context.mounted) return;

    try {
      await ref
          .read(operationsRepositoryProvider)
          .savePurchaseOrder(order: result, staff: staff);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _markOrdered(BuildContext context, PurchaseOrder order) async {
    final confirmed = await _confirm(
      context,
      title: 'Mark order as ordered?',
      message:
          'This locks the purchase order details until it is received or cancelled.',
      confirmLabel: 'Mark Ordered',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref
          .read(operationsRepositoryProvider)
          .markPurchaseOrderOrdered(order.id);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _receive(
    BuildContext context,
    PurchaseOrder order,
    StaffMember staff,
  ) async {
    final confirmed = await _confirm(
      context,
      title: 'Receive purchase order?',
      message:
          'Receiving this order increases inventory quantities, updates unit costs, records stock movements and creates an ingredient expense.',
      confirmLabel: 'Receive Stock',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref
          .read(operationsRepositoryProvider)
          .receivePurchaseOrder(id: order.id, staff: staff);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _cancel(BuildContext context, PurchaseOrder order) async {
    final confirmed = await _confirm(
      context,
      title: 'Cancel purchase order?',
      message: 'Cancelled purchase orders cannot be received.',
      confirmLabel: 'Cancel Order',
    );
    if (!confirmed || !context.mounted) return;
    try {
      await ref
          .read(operationsRepositoryProvider)
          .cancelPurchaseOrder(order.id);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<bool> _confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String confirmLabel,
  }) async {
    return await showDialog<bool>(
          context: context,
          builder: (_) => AlertDialog(
            title: Text(title),
            content: Text(message),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Back'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(context, true),
                child: Text(confirmLabel),
              ),
            ],
          ),
        ) ??
        false;
  }
}

class _PurchaseOrderSummary extends StatelessWidget {
  const _PurchaseOrderSummary({
    required this.total,
    required this.drafts,
    required this.ordered,
    required this.received,
  });

  final int total;
  final int drafts;
  final int ordered;
  final int received;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 720;
          final title = Row(
            children: [
              Container(
                width: 46,
                height: 46,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.shopping_cart_checkout_outlined,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Purchasing Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$total purchase order${total == 1 ? '' : 's'} tracked',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );
          final metrics = [
            _PoMetric(label: 'Draft', value: '$drafts'),
            _PoMetric(label: 'Ordered', value: '$ordered'),
            _PoMetric(label: 'Received', value: '$received'),
          ];

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                Row(
                  children: [
                    for (var i = 0; i < metrics.length; i++) ...[
                      Expanded(child: metrics[i]),
                      if (i != metrics.length - 1) const SizedBox(width: 8),
                    ],
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 24),
              for (var i = 0; i < metrics.length; i++) ...[
                Expanded(flex: 2, child: metrics[i]),
                if (i != metrics.length - 1) const SizedBox(width: 10),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PoMetric extends StatelessWidget {
  const _PoMetric({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(value, style: const TextStyle(fontWeight: FontWeight.w800)),
          Text(label, style: Theme.of(context).textTheme.bodySmall),
        ],
      ),
    );
  }
}

class _PurchaseOrderFilters extends StatelessWidget {
  const _PurchaseOrderFilters({
    required this.search,
    required this.status,
    required this.onSearchChanged,
    required this.onStatusChanged,
  });

  final TextEditingController search;
  final PurchaseOrderStatus? status;
  final VoidCallback onSearchChanged;
  final ValueChanged<PurchaseOrderStatus?> onStatusChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchBox = TextField(
          controller: search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Search purchase orders',
            hintText: 'Supplier, item or order ID',
            suffixIcon: search.text.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      search.clear();
                      onSearchChanged();
                    },
                    icon: const Icon(Icons.clear),
                  ),
          ),
          onChanged: (_) => onSearchChanged(),
        );
        final filterBox = DropdownButtonFormField<PurchaseOrderStatus?>(
          initialValue: status,
          decoration: const InputDecoration(labelText: 'Status'),
          items: [
            const DropdownMenuItem<PurchaseOrderStatus?>(
              value: null,
              child: Text('All'),
            ),
            ...PurchaseOrderStatus.values.map(
              (value) => DropdownMenuItem<PurchaseOrderStatus?>(
                value: value,
                child: Text(prettyEnum(value)),
              ),
            ),
          ],
          onChanged: onStatusChanged,
        );

        if (constraints.maxWidth < 700) {
          return Column(
            children: [searchBox, const SizedBox(height: 10), filterBox],
          );
        }
        return Row(
          children: [
            Expanded(child: searchBox),
            const SizedBox(width: 10),
            SizedBox(width: 220, child: filterBox),
          ],
        );
      },
    );
  }
}

class _PurchaseOrderCard extends StatelessWidget {
  const _PurchaseOrderCard({
    required this.order,
    required this.onEdit,
    required this.onOrdered,
    required this.onReceive,
    required this.onCancel,
  });

  final PurchaseOrder order;
  final VoidCallback? onEdit;
  final VoidCallback? onOrdered;
  final VoidCallback? onReceive;
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final statusColor = switch (order.status) {
      PurchaseOrderStatus.draft => scheme.surfaceContainerHighest,
      PurchaseOrderStatus.ordered => scheme.secondaryContainer,
      PurchaseOrderStatus.received => scheme.primaryContainer,
      PurchaseOrderStatus.cancelled => scheme.errorContainer,
    };

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(15),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(13),
                  ),
                  child: const Icon(Icons.local_shipping_outlined),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        order.supplierName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'PO ${_short(order.id)}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 9,
                    vertical: 5,
                  ),
                  decoration: BoxDecoration(
                    color: statusColor,
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Text(
                    prettyEnum(order.status),
                    style: Theme.of(context).textTheme.labelMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 13),
            for (final line in order.lines.take(4))
              Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        '${line.quantity} ${line.unit} · ${line.itemName}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(formatMoney(line.lineTotalCents)),
                  ],
                ),
              ),
            if (order.lines.length > 4)
              Text(
                '+${order.lines.length - 4} more item${order.lines.length - 4 == 1 ? '' : 's'}',
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            const Divider(height: 22),
            Row(
              children: [
                Expanded(
                  child: Text(
                    DateFormat.yMMMd().add_jm().format(order.createdAt),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
                Text(
                  formatMoney(order.totalCents),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    color: scheme.primary,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
            if (onEdit != null ||
                onOrdered != null ||
                onReceive != null ||
                onCancel != null) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.end,
                children: [
                  if (onEdit != null)
                    OutlinedButton.icon(
                      onPressed: onEdit,
                      icon: const Icon(Icons.edit_outlined, size: 18),
                      label: const Text('Edit'),
                    ),
                  if (onOrdered != null)
                    FilledButton.tonalIcon(
                      onPressed: onOrdered,
                      icon: const Icon(Icons.send_outlined, size: 18),
                      label: const Text('Mark Ordered'),
                    ),
                  if (onReceive != null)
                    FilledButton.icon(
                      onPressed: onReceive,
                      icon: const Icon(Icons.inventory_2_outlined, size: 18),
                      label: const Text('Receive Stock'),
                    ),
                  if (onCancel != null)
                    TextButton(
                      onPressed: onCancel,
                      child: const Text('Cancel'),
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  String _short(String id) => id.length <= 8 ? id : id.substring(0, 8);
}

class _PurchaseOrderDialog extends StatefulWidget {
  const _PurchaseOrderDialog({
    required this.existing,
    required this.suppliers,
    required this.inventory,
  });

  final PurchaseOrder? existing;
  final List<Supplier> suppliers;
  final List<InventoryItem> inventory;

  @override
  State<_PurchaseOrderDialog> createState() => _PurchaseOrderDialogState();
}

class _PurchaseOrderDialogState extends State<_PurchaseOrderDialog> {
  String? supplierId;
  late final TextEditingController notes;
  final lines = <_PurchaseOrderLineDraft>[];

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    supplierId = existing?.supplierId;
    notes = TextEditingController(text: existing?.notes ?? '');
    if (existing != null) {
      for (final line in existing.lines) {
        lines.add(_PurchaseOrderLineDraft.fromLine(line));
      }
    }
    if (lines.isEmpty) lines.add(_PurchaseOrderLineDraft());
  }

  @override
  void dispose() {
    notes.dispose();
    for (final line in lines) {
      line.dispose();
    }
    super.dispose();
  }

  bool get _valid {
    if (supplierId == null || lines.isEmpty) return false;
    final ids = <String>{};
    for (final line in lines) {
      final id = line.inventoryItemId;
      final quantity = double.tryParse(line.quantity.text.trim());
      final cost = double.tryParse(line.unitCost.text.trim());
      if (id == null ||
          !ids.add(id) ||
          quantity == null ||
          quantity <= 0 ||
          cost == null ||
          cost < 0) {
        return false;
      }
    }
    return true;
  }

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _valid;
    if (supplierId != existing.supplierId ||
        notes.text.trim() != existing.notes.trim()) {
      return true;
    }
    if (lines.length != existing.lines.length) return true;
    for (var i = 0; i < lines.length; i++) {
      final draft = lines[i];
      final original = existing.lines[i];
      final qty = double.tryParse(draft.quantity.text.trim());
      final cost = double.tryParse(draft.unitCost.text.trim());
      if (draft.inventoryItemId != original.inventoryItemId ||
          qty != original.quantity ||
          cost == null ||
          (cost * 100).round() != original.unitCostCents) {
        return true;
      }
    }
    return false;
  }

  bool get _canSave => _valid && _hasChanges;

  @override
  Widget build(BuildContext context) {
    final selectedSupplier = widget.suppliers
        .where((supplier) => supplier.id == supplierId)
        .firstOrNull;

    return AlertDialog(
      title: Text(
        widget.existing == null ? 'New purchase order' : 'Edit purchase order',
      ),
      content: SizedBox(
        width: 720,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DropdownButtonFormField<String>(
                initialValue: supplierId,
                decoration: const InputDecoration(labelText: 'Supplier'),
                items: widget.suppliers
                    .map(
                      (supplier) => DropdownMenuItem(
                        value: supplier.id,
                        child: Text(supplier.name),
                      ),
                    )
                    .toList(),
                onChanged: (value) => setState(() => supplierId = value),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: notes,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Notes'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 18),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Items',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () =>
                        setState(() => lines.add(_PurchaseOrderLineDraft())),
                    icon: const Icon(Icons.add),
                    label: const Text('Add Line'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              for (var index = 0; index < lines.length; index++) ...[
                _PurchaseOrderLineEditor(
                  draft: lines[index],
                  inventory: widget.inventory,
                  onChanged: () => setState(() {}),
                  onRemove: lines.length == 1
                      ? null
                      : () {
                          setState(() {
                            final removed = lines.removeAt(index);
                            removed.dispose();
                          });
                        },
                ),
                if (index != lines.length - 1) const SizedBox(height: 10),
              ],
              if (selectedSupplier != null &&
                  selectedSupplier.phone.trim().isNotEmpty) ...[
                const SizedBox(height: 14),
                Text(
                  'Supplier contact: ${selectedSupplier.phone}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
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
          onPressed: _canSave && selectedSupplier != null
              ? () {
                  final poLines = <PurchaseOrderLine>[];
                  for (final line in lines) {
                    final item = widget.inventory.firstWhere(
                      (item) => item.id == line.inventoryItemId,
                    );
                    poLines.add(
                      PurchaseOrderLine(
                        inventoryItemId: item.id,
                        itemName: item.name,
                        unit: item.unit,
                        quantity: double.parse(line.quantity.text.trim()),
                        unitCostCents:
                            (double.parse(line.unitCost.text.trim()) * 100)
                                .round(),
                      ),
                    );
                  }
                  Navigator.pop(
                    context,
                    PurchaseOrder(
                      id: widget.existing?.id ?? '',
                      supplierId: selectedSupplier.id,
                      supplierName: selectedSupplier.name,
                      status: PurchaseOrderStatus.draft,
                      lines: poLines,
                      notes: notes.text.trim(),
                      createdByStaffId: widget.existing?.createdByStaffId ?? '',
                      createdByStaffName:
                          widget.existing?.createdByStaffName ?? '',
                      createdAt: widget.existing?.createdAt ?? DateTime.now(),
                    ),
                  );
                }
              : null,
          child: const Text('Save Draft'),
        ),
      ],
    );
  }
}

class _PurchaseOrderLineDraft {
  _PurchaseOrderLineDraft({
    this.inventoryItemId,
    String quantity = '1',
    String unitCost = '0.00',
  }) : quantity = TextEditingController(text: quantity),
       unitCost = TextEditingController(text: unitCost);

  factory _PurchaseOrderLineDraft.fromLine(PurchaseOrderLine line) =>
      _PurchaseOrderLineDraft(
        inventoryItemId: line.inventoryItemId,
        quantity: '${line.quantity}',
        unitCost: (line.unitCostCents / 100).toStringAsFixed(2),
      );

  String? inventoryItemId;
  final TextEditingController quantity;
  final TextEditingController unitCost;

  void dispose() {
    quantity.dispose();
    unitCost.dispose();
  }
}

class _PurchaseOrderLineEditor extends StatelessWidget {
  const _PurchaseOrderLineEditor({
    required this.draft,
    required this.inventory,
    required this.onChanged,
    required this.onRemove,
  });

  final _PurchaseOrderLineDraft draft;
  final List<InventoryItem> inventory;
  final VoidCallback onChanged;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(14),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemField = DropdownButtonFormField<String>(
            initialValue: draft.inventoryItemId,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Inventory item'),
            items: inventory
                .map(
                  (item) =>
                      DropdownMenuItem(value: item.id, child: Text(item.name)),
                )
                .toList(),
            onChanged: (value) {
              draft.inventoryItemId = value;
              if (value != null) {
                final item = inventory.firstWhere((item) => item.id == value);
                draft.unitCost.text = (item.costPerUnitCents / 100)
                    .toStringAsFixed(2);
              }
              onChanged();
            },
          );
          final quantityField = TextField(
            controller: draft.quantity,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Quantity'),
            onChanged: (_) => onChanged(),
          );
          final costField = TextField(
            controller: draft.unitCost,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Unit cost (MYR)'),
            onChanged: (_) => onChanged(),
          );

          if (constraints.maxWidth < 580) {
            return Column(
              children: [
                itemField,
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(child: quantityField),
                    const SizedBox(width: 10),
                    Expanded(child: costField),
                    if (onRemove != null) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Remove line',
                        onPressed: onRemove,
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ],
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: itemField),
              const SizedBox(width: 10),
              Expanded(child: quantityField),
              const SizedBox(width: 10),
              Expanded(child: costField),
              if (onRemove != null) ...[
                const SizedBox(width: 4),
                IconButton(
                  tooltip: 'Remove line',
                  onPressed: onRemove,
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _PurchaseOrderEmptyState extends StatelessWidget {
  const _PurchaseOrderEmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(
            Icons.shopping_cart_checkout_outlined,
            size: 48,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No purchase orders found',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Create a purchase order to restock inventory from a supplier.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
