import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class SuppliersScreen extends ConsumerStatefulWidget {
  const SuppliersScreen({super.key, this.embedded = false});
  final bool embedded;

  @override
  ConsumerState<SuppliersScreen> createState() => _SuppliersScreenState();
}

class _SuppliersScreenState extends ConsumerState<SuppliersScreen> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final suppliers = ref.watch(suppliersProvider);

    return Scaffold(
      appBar: widget.embedded ? null : AppBar(title: const Text('Suppliers')),
      body: suppliers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final q = search.text.trim().toLowerCase();
          final filtered = items.where((supplier) {
            if (q.isEmpty) return true;
            return supplier.name.toLowerCase().contains(q) ||
                supplier.contactPerson.toLowerCase().contains(q) ||
                supplier.phone.toLowerCase().contains(q) ||
                supplier.email.toLowerCase().contains(q);
          }).toList();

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
                    _SupplierSummary(count: items.length),
                    const SizedBox(height: 16),
                    TextField(
                      controller: search,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(Icons.search),
                        labelText: 'Search suppliers',
                        hintText: 'Name, contact, phone or email',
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
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Supplier Details',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        TextButton.icon(
                          onPressed: () => _edit(context, null),
                          icon: const Icon(Icons.add),
                          label: const Text('Add'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    if (filtered.isEmpty)
                      const _SupplierEmptyState()
                    else
                      Wrap(
                        spacing: spacing,
                        runSpacing: spacing,
                        children: [
                          for (final supplier in filtered)
                            SizedBox(
                              width: cardWidth,
                              child: _SupplierCard(
                                supplier: supplier,
                                onEdit: () => _edit(context, supplier),
                                onDelete: () => _delete(context, supplier),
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
    );
  }

  Future<void> _edit(BuildContext context, Supplier? existing) async {
    final result = await showDialog<Supplier>(
      context: context,
      builder: (_) => _SupplierDialog(existing),
    );
    if (result == null || !context.mounted) return;

    try {
      await ref.read(operationsRepositoryProvider).saveSupplier(result);
    } catch (e) {
      await showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, Supplier supplier) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete supplier?'),
        content: Text(
          'Delete ${supplier.name}? This is only allowed when no inventory '
          'item is linked to this supplier.',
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
      await ref.read(operationsRepositoryProvider).deleteSupplier(supplier.id);
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _SupplierSummary extends StatelessWidget {
  const _SupplierSummary({required this.count});
  final int count;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        children: [
          Container(
            width: 46,
            height: 46,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: scheme.primary,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(Icons.local_shipping_outlined, color: scheme.onPrimary),
          ),
          const SizedBox(width: 13),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Supplier Management',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    color: scheme.onPrimaryContainer,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$count supplier${count == 1 ? '' : 's'} available for inventory',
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

class _SupplierCard extends StatelessWidget {
  const _SupplierCard({
    required this.supplier,
    required this.onEdit,
    required this.onDelete,
  });

  final Supplier supplier;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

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
                  child: Icon(
                    Icons.local_shipping_outlined,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Text(
                    supplier.name,
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'More actions',
                  onSelected: (value) {
                    if (value == 'edit') onEdit();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 13),
            _SupplierInfoRow(
              icon: Icons.person_outline,
              label: 'Contact',
              value: supplier.contactPerson,
            ),
            _SupplierInfoRow(
              icon: Icons.phone_outlined,
              label: 'Phone',
              value: supplier.phone,
            ),
            _SupplierInfoRow(
              icon: Icons.email_outlined,
              label: 'Email',
              value: supplier.email,
            ),
            _SupplierInfoRow(
              icon: Icons.location_on_outlined,
              label: 'Address',
              value: supplier.address,
            ),
            if (supplier.notes.trim().isNotEmpty) ...[
              const Divider(height: 20),
              Text(
                supplier.notes,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(
                  context,
                ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _SupplierInfoRow extends StatelessWidget {
  const _SupplierInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final display = value.trim().isEmpty ? '—' : value.trim();
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 7),
          SizedBox(
            width: 62,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(child: Text(display)),
        ],
      ),
    );
  }
}

class _SupplierEmptyState extends StatelessWidget {
  const _SupplierEmptyState();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(
            Icons.local_shipping_outlined,
            size: 48,
            color: scheme.onSurfaceVariant,
          ),
          const SizedBox(height: 12),
          Text(
            'No suppliers found',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            'Add a supplier or change your search.',
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _SupplierDialog extends StatefulWidget {
  const _SupplierDialog(this.existing);
  final Supplier? existing;

  @override
  State<_SupplierDialog> createState() => _SupplierDialogState();
}

class _SupplierDialogState extends State<_SupplierDialog> {
  late final TextEditingController name;
  late final TextEditingController contactPerson;
  late final TextEditingController phone;
  late final TextEditingController email;
  late final TextEditingController address;
  late final TextEditingController notes;

  @override
  void initState() {
    super.initState();
    final supplier = widget.existing;
    name = TextEditingController(text: supplier?.name ?? '');
    contactPerson = TextEditingController(text: supplier?.contactPerson ?? '');
    phone = TextEditingController(text: supplier?.phone ?? '');
    email = TextEditingController(text: supplier?.email ?? '');
    address = TextEditingController(text: supplier?.address ?? '');
    notes = TextEditingController(text: supplier?.notes ?? '');
  }

  @override
  void dispose() {
    name.dispose();
    contactPerson.dispose();
    phone.dispose();
    email.dispose();
    address.dispose();
    notes.dispose();
    super.dispose();
  }

  bool get _hasValidInput => name.text.trim().isNotEmpty;

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _hasValidInput;

    return existing.name.trim() != name.text.trim() ||
        existing.contactPerson.trim() != contactPerson.text.trim() ||
        existing.phone.trim() != phone.text.trim() ||
        existing.email.trim() != email.text.trim() ||
        existing.address.trim() != address.text.trim() ||
        existing.notes.trim() != notes.text.trim();
  }

  bool get _canSave => _hasValidInput && _hasChanges;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'New supplier' : 'Edit supplier'),
    content: SizedBox(
      width: 500,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              decoration: const InputDecoration(labelText: 'Supplier name'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: contactPerson,
              decoration: const InputDecoration(labelText: 'Contact person'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(labelText: 'Phone'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(labelText: 'Email'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: address,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Address'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notes,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Notes'),
              onChanged: (_) => setState(() {}),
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
                Supplier(
                  id: widget.existing?.id ?? '',
                  name: name.text.trim(),
                  contactPerson: contactPerson.text.trim(),
                  phone: phone.text.trim(),
                  email: email.text.trim(),
                  address: address.text.trim(),
                  notes: notes.text.trim(),
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}
