import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class ExpensesScreen extends ConsumerStatefulWidget {
  const ExpensesScreen({super.key});

  @override
  ConsumerState<ExpensesScreen> createState() => _ExpensesScreenState();
}

class _ExpensesScreenState extends ConsumerState<ExpensesScreen> {
  final search = TextEditingController();
  ExpenseCategory? categoryFilter;

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final expenses = ref.watch(expensesProvider);
    final suppliers = ref.watch(suppliersProvider);
    final openDrawer = ref.watch(openCashDrawerProvider);
    final staff = ref.watch(staffSessionProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Expenses')),
      body: expenses.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) => suppliers.when(
          loading: () => const Center(child: CircularProgressIndicator()),
          error: (e, _) => Center(child: Text('$e')),
          data: (supplierItems) {
            final q = search.text.trim().toLowerCase();
            final filtered = items.where((expense) {
              final matchesSearch =
                  q.isEmpty ||
                  expense.description.toLowerCase().contains(q) ||
                  (expense.supplierName ?? '').toLowerCase().contains(q) ||
                  expense.staffName.toLowerCase().contains(q) ||
                  prettyEnum(expense.paymentMethod).toLowerCase().contains(q);
              final matchesCategory =
                  categoryFilter == null || expense.category == categoryFilter;
              return matchesSearch && matchesCategory;
            }).toList();

            final totalCents = items.fold<int>(
              0,
              (sum, expense) => sum + expense.amountCents,
            );
            final ingredientCents = items
                .where(
                  (expense) => expense.category == ExpenseCategory.ingredients,
                )
                .fold<int>(0, (sum, expense) => sum + expense.amountCents);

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
                      _ExpenseSummary(
                        count: items.length,
                        totalCents: totalCents,
                        ingredientCents: ingredientCents,
                      ),
                      const SizedBox(height: 16),
                      _ExpenseFilters(
                        search: search,
                        category: categoryFilter,
                        onSearchChanged: () => setState(() {}),
                        onCategoryChanged: (value) =>
                            setState(() => categoryFilter = value),
                      ),
                      const SizedBox(height: 16),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Expense Records',
                              style: Theme.of(context).textTheme.titleLarge
                                  ?.copyWith(fontWeight: FontWeight.w800),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: staff == null
                                ? null
                                : () => _edit(
                                    context,
                                    null,
                                    supplierItems,
                                    staff,
                                    openDrawer.value,
                                  ),
                            icon: const Icon(Icons.add),
                            label: const Text('Add'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (filtered.isEmpty)
                        const _ExpenseEmptyState()
                      else
                        Wrap(
                          spacing: spacing,
                          runSpacing: spacing,
                          children: [
                            for (final expense in filtered)
                              SizedBox(
                                width: cardWidth,
                                child: _ExpenseCard(
                                  expense: expense,
                                  onEdit:
                                      staff == null ||
                                          expense.source == 'purchaseOrder'
                                      ? null
                                      : () => _edit(
                                          context,
                                          expense,
                                          supplierItems,
                                          staff,
                                          openDrawer.value,
                                        ),
                                  onDelete: expense.source == 'purchaseOrder'
                                      ? null
                                      : () => _delete(context, expense),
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
    );
  }

  Future<void> _edit(
    BuildContext context,
    ExpenseRecord? existing,
    List<Supplier> suppliers,
    StaffMember staff,
    CashDrawerSession? openDrawer,
  ) async {
    final result = await showDialog<ExpenseRecord>(
      context: context,
      builder: (_) => _ExpenseDialog(
        existing: existing,
        suppliers: suppliers,
        openDrawer: openDrawer,
      ),
    );
    if (result == null || !context.mounted) return;
    try {
      await ref
          .read(operationsRepositoryProvider)
          .saveExpense(expense: result, staff: staff);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, ExpenseRecord expense) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete expense?'),
        content: Text(
          'Delete ${formatMoney(expense.amountCents)} · ${expense.description}?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;
    try {
      await ref.read(operationsRepositoryProvider).deleteExpense(expense.id);
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _ExpenseSummary extends StatelessWidget {
  const _ExpenseSummary({
    required this.count,
    required this.totalCents,
    required this.ingredientCents,
  });

  final int count;
  final int totalCents;
  final int ingredientCents;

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
          final compact = constraints.maxWidth < 700;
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
                  Icons.account_balance_wallet_outlined,
                  color: scheme.onPrimary,
                ),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Expense Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    Text(
                      '$count expense record${count == 1 ? '' : 's'}',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );
          final total = _ExpenseMetric(
            label: 'Total expenses',
            value: formatMoney(totalCents),
          );
          final ingredients = _ExpenseMetric(
            label: 'Ingredients',
            value: formatMoney(ingredientCents),
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                total,
                const SizedBox(height: 8),
                ingredients,
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 24),
              Expanded(flex: 2, child: total),
              const SizedBox(width: 10),
              Expanded(flex: 2, child: ingredients),
            ],
          );
        },
      ),
    );
  }
}

class _ExpenseMetric extends StatelessWidget {
  const _ExpenseMetric({required this.label, required this.value});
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

class _ExpenseFilters extends StatelessWidget {
  const _ExpenseFilters({
    required this.search,
    required this.category,
    required this.onSearchChanged,
    required this.onCategoryChanged,
  });

  final TextEditingController search;
  final ExpenseCategory? category;
  final VoidCallback onSearchChanged;
  final ValueChanged<ExpenseCategory?> onCategoryChanged;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final searchBox = TextField(
          controller: search,
          decoration: InputDecoration(
            prefixIcon: const Icon(Icons.search),
            labelText: 'Search expenses',
            hintText: 'Description, supplier or staff',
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
        final filterBox = DropdownButtonFormField<ExpenseCategory?>(
          initialValue: category,
          decoration: const InputDecoration(labelText: 'Category'),
          items: [
            const DropdownMenuItem<ExpenseCategory?>(
              value: null,
              child: Text('All'),
            ),
            ...ExpenseCategory.values.map(
              (value) => DropdownMenuItem<ExpenseCategory?>(
                value: value,
                child: Text(prettyEnum(value)),
              ),
            ),
          ],
          onChanged: onCategoryChanged,
        );

        final filterWidth = constraints.maxWidth < 700 ? 170.0 : 220.0;

        return Row(
          children: [
            Expanded(child: searchBox),
            const SizedBox(width: 10),
            SizedBox(width: filterWidth, child: filterBox),
          ],
        );
      },
    );
  }
}

class _ExpenseCard extends StatelessWidget {
  const _ExpenseCard({
    required this.expense,
    required this.onEdit,
    required this.onDelete,
  });

  final ExpenseRecord expense;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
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
                  child: const Icon(Icons.receipt_long_outlined),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        formatMoney(expense.amountCents),
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                          color: scheme.primary,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(prettyEnum(expense.category)),
                    ],
                  ),
                ),
                if (expense.source == 'purchaseOrder')
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.secondaryContainer,
                      borderRadius: BorderRadius.circular(9),
                    ),
                    child: const Text('Purchase Order'),
                  )
                else if (onEdit != null || onDelete != null)
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') onEdit?.call();
                      if (value == 'delete') onDelete?.call();
                    },
                    itemBuilder: (_) => [
                      if (onEdit != null)
                        const PopupMenuItem(value: 'edit', child: Text('Edit')),
                      if (onDelete != null)
                        const PopupMenuItem(
                          value: 'delete',
                          child: Text('Delete'),
                        ),
                    ],
                  ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              expense.description,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            if (expense.supplierName?.trim().isNotEmpty == true) ...[
              const SizedBox(height: 7),
              _ExpenseInfoRow(label: 'Supplier', value: expense.supplierName!),
            ],
            const SizedBox(height: 7),
            _ExpenseInfoRow(
              label: 'Payment',
              value: prettyEnum(expense.paymentMethod),
            ),
            const SizedBox(height: 7),
            _ExpenseInfoRow(
              label: 'Date',
              value: DateFormat.yMMMd().format(expense.incurredAt),
            ),
            const SizedBox(height: 7),
            _ExpenseInfoRow(label: 'Staff', value: expense.staffName),
          ],
        ),
      ),
    );
  }
}

class _ExpenseInfoRow extends StatelessWidget {
  const _ExpenseInfoRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      SizedBox(
        width: 65,
        child: Text(
          label,
          style: Theme.of(context).textTheme.bodySmall?.copyWith(
            color: Theme.of(context).colorScheme.onSurfaceVariant,
          ),
        ),
      ),
      Expanded(child: Text(value)),
    ],
  );
}

class _ExpenseDialog extends StatefulWidget {
  const _ExpenseDialog({
    required this.existing,
    required this.suppliers,
    required this.openDrawer,
  });

  final ExpenseRecord? existing;
  final List<Supplier> suppliers;
  final CashDrawerSession? openDrawer;

  @override
  State<_ExpenseDialog> createState() => _ExpenseDialogState();
}

class _ExpenseDialogState extends State<_ExpenseDialog> {
  late ExpenseCategory category;
  late ExpensePaymentMethod paymentMethod;
  String? supplierId;
  late DateTime incurredAt;
  late final TextEditingController amount;
  late final TextEditingController description;

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    category = existing?.category ?? ExpenseCategory.other;
    paymentMethod = existing?.paymentMethod ?? ExpensePaymentMethod.other;
    supplierId = existing?.supplierId;
    incurredAt = existing?.incurredAt ?? DateTime.now();
    amount = TextEditingController(
      text: existing == null
          ? ''
          : (existing.amountCents / 100).toStringAsFixed(2),
    );
    description = TextEditingController(text: existing?.description ?? '');
  }

  @override
  void dispose() {
    amount.dispose();
    description.dispose();
    super.dispose();
  }

  int? get _amountCents {
    final value = double.tryParse(amount.text.trim());
    if (value == null || value <= 0) return null;
    return (value * 100).round();
  }

  bool get _valid => _amountCents != null && description.text.trim().isNotEmpty;

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _valid;
    return existing.category != category ||
        existing.paymentMethod != paymentMethod ||
        existing.amountCents != _amountCents ||
        existing.description.trim() != description.text.trim() ||
        existing.supplierId != supplierId ||
        !_sameDay(existing.incurredAt, incurredAt);
  }

  bool get _canSave {
    final drawerReady =
        paymentMethod != ExpensePaymentMethod.cashDrawer ||
        widget.existing?.cashDrawerSessionId != null ||
        widget.openDrawer != null;
    return _valid && _hasChanges && drawerReady;
  }

  @override
  Widget build(BuildContext context) {
    final selectedSupplier = widget.suppliers
        .where((supplier) => supplier.id == supplierId)
        .firstOrNull;

    return AlertDialog(
      title: Text(widget.existing == null ? 'New expense' : 'Edit expense'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<ExpenseCategory>(
                initialValue: category,
                decoration: const InputDecoration(labelText: 'Category'),
                items: ExpenseCategory.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(prettyEnum(value)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) setState(() => category = value);
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(labelText: 'Amount (MYR)'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<ExpensePaymentMethod>(
                initialValue: paymentMethod,
                decoration: const InputDecoration(labelText: 'Payment method'),
                items: ExpensePaymentMethod.values
                    .map(
                      (value) => DropdownMenuItem(
                        value: value,
                        child: Text(prettyEnum(value)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setState(() => paymentMethod = value);
                  }
                },
              ),
              if (paymentMethod == ExpensePaymentMethod.cashDrawer) ...[
                const SizedBox(height: 8),
                _CashDrawerExpenseNotice(
                  drawerOpen: widget.openDrawer != null,
                  existingLinkedDrawer:
                      widget.existing?.cashDrawerSessionId != null,
                ),
              ],
              const SizedBox(height: 10),
              DropdownButtonFormField<String?>(
                initialValue: supplierId,
                decoration: const InputDecoration(
                  labelText: 'Supplier (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('No supplier'),
                  ),
                  ...widget.suppliers.map(
                    (supplier) => DropdownMenuItem<String?>(
                      value: supplier.id,
                      child: Text(supplier.name),
                    ),
                  ),
                ],
                onChanged: (value) => setState(() => supplierId = value),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: description,
                maxLines: 2,
                decoration: const InputDecoration(labelText: 'Description'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calendar_today_outlined),
                title: const Text('Expense date'),
                subtitle: Text(DateFormat.yMMMd().format(incurredAt)),
                trailing: const Icon(Icons.chevron_right),
                onTap: () async {
                  final picked = await showDatePicker(
                    context: context,
                    initialDate: incurredAt,
                    firstDate: DateTime(2020),
                    lastDate: DateTime.now().add(const Duration(days: 1)),
                  );
                  if (picked != null) setState(() => incurredAt = picked);
                },
              ),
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
          onPressed: _canSave
              ? () => Navigator.pop(
                  context,
                  ExpenseRecord(
                    id: widget.existing?.id ?? '',
                    category: category,
                    amountCents: _amountCents!,
                    description: description.text.trim(),
                    incurredAt: incurredAt,
                    staffId: widget.existing?.staffId ?? '',
                    staffName: widget.existing?.staffName ?? '',
                    paymentMethod: paymentMethod,
                    supplierId: selectedSupplier?.id,
                    supplierName: selectedSupplier?.name,
                    source: widget.existing?.source,
                    referenceId: widget.existing?.referenceId,
                    cashDrawerSessionId: widget.existing?.cashDrawerSessionId,
                    cashDrawerAdjustmentId:
                        widget.existing?.cashDrawerAdjustmentId,
                  ),
                )
              : null,
          child: const Text('Save'),
        ),
      ],
    );
  }

  bool _sameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;
}

class _CashDrawerExpenseNotice extends StatelessWidget {
  const _CashDrawerExpenseNotice({
    required this.drawerOpen,
    required this.existingLinkedDrawer,
  });

  final bool drawerOpen;
  final bool existingLinkedDrawer;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final available = drawerOpen || existingLinkedDrawer;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: available
            ? scheme.primaryContainer.withValues(alpha: 0.55)
            : scheme.errorContainer,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            available
                ? Icons.point_of_sale_outlined
                : Icons.warning_amber_outlined,
            size: 18,
            color: available
                ? scheme.onPrimaryContainer
                : scheme.onErrorContainer,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              existingLinkedDrawer
                  ? 'This expense is linked to its cash drawer movement. '
                        'FoodHub keeps the expense and Cash Out amount in sync '
                        'while that drawer is still open.'
                  : drawerOpen
                  ? 'Saving this expense will automatically create the '
                        'matching Cash Out movement in the open drawer.'
                  : 'No cash drawer is open. Open the Cash Drawer before '
                        'saving an expense with this payment method.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: available
                    ? scheme.onPrimaryContainer
                    : scheme.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _ExpenseEmptyState extends StatelessWidget {
  const _ExpenseEmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 48,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No expenses found',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Ingredient purchases and operating expenses will appear here.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}
