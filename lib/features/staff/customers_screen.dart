import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class CustomersScreen extends ConsumerStatefulWidget {
  const CustomersScreen({super.key});

  @override
  ConsumerState<CustomersScreen> createState() => _CustomersScreenState();
}

class _CustomersScreenState extends ConsumerState<CustomersScreen> {
  final search = TextEditingController();

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final customers = ref.watch(customersProvider);

    return Scaffold(
      appBar: AppBar(title: const Text('Customers')),
      body: customers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final query = search.text.trim().toLowerCase();
          final filtered = items.where((customer) {
            if (query.isEmpty) return true;
            return [
              customer.name,
              customer.phone,
              customer.email,
              _customerGenderLabel(customer.gender),
              customer.birthday == null
                  ? ''
                  : DateFormat.yMMMd().format(customer.birthday!),
              customer.notes,
            ].any((value) => value.toLowerCase().contains(query));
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
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 1440),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _CustomerOverview(items: items),
                        const SizedBox(height: 16),
                        TextField(
                          controller: search,
                          onChanged: (_) => setState(() {}),
                          decoration: InputDecoration(
                            prefixIcon: const Icon(Icons.search),
                            hintText: 'Search customers',
                            labelText:
                                'Name, phone, email, gender, birthday or notes',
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
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Customer Records',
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
                        const SizedBox(height: 10),
                        if (filtered.isEmpty)
                          _CustomerEmptyState(hasSearch: query.isNotEmpty)
                        else
                          Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (final customer in filtered)
                                SizedBox(
                                  width: cardWidth,
                                  child: _CustomerCard(
                                    customer: customer,
                                    onEdit: () => _edit(context, customer),
                                    onDelete: () => _delete(context, customer),
                                  ),
                                ),
                            ],
                          ),
                      ],
                    ),
                  ),
                ),
              );
            },
          );
        },
      ),
    );
  }

  Future<void> _edit(BuildContext context, CustomerRecord? existing) async {
    final result = await showDialog<CustomerRecord>(
      context: context,
      builder: (_) => _CustomerDialog(existing),
    );
    if (result == null || !context.mounted) return;

    try {
      await ref.read(operationsRepositoryProvider).saveCustomer(result);
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, CustomerRecord customer) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete customer?'),
        content: Text(
          customer.name.trim().isEmpty
              ? 'Delete this customer record?'
              : 'Delete ${customer.name}?',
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
      await ref.read(operationsRepositoryProvider).deleteCustomer(customer.id);
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }
}

class _CustomerOverview extends StatelessWidget {
  const _CustomerOverview({required this.items});

  final List<CustomerRecord> items;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final withPhone = items
        .where((customer) => customer.phone.isNotEmpty)
        .length;
    final withEmail = items
        .where((customer) => customer.email.isNotEmpty)
        .length;
    final withNotes = items
        .where((customer) => customer.notes.isNotEmpty)
        .length;

    final metrics = [
      _CustomerMetric(
        label: 'Records',
        value: '${items.length}',
        icon: Icons.people_outline,
      ),
      _CustomerMetric(
        label: 'With phone',
        value: '$withPhone',
        icon: Icons.phone_outlined,
      ),
      _CustomerMetric(
        label: 'With email',
        value: '$withEmail',
        icon: Icons.email_outlined,
      ),
      _CustomerMetric(
        label: 'With notes',
        value: '$withNotes',
        icon: Icons.notes_outlined,
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;

          final title = Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.people_outline, color: scheme.onPrimary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Customer Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${items.length} customer record${items.length == 1 ? '' : 's'}',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                title,
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(child: metrics[0]),
                    const SizedBox(width: 8),
                    Expanded(child: metrics[1]),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(child: metrics[2]),
                    const SizedBox(width: 8),
                    Expanded(child: metrics[3]),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              Expanded(flex: 3, child: title),
              const SizedBox(width: 20),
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

class _CustomerMetric extends StatelessWidget {
  const _CustomerMetric({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  value,
                  style: const TextStyle(fontWeight: FontWeight.w800),
                ),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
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

class _CustomerCard extends StatelessWidget {
  const _CustomerCard({
    required this.customer,
    required this.onEdit,
    required this.onDelete,
  });

  final CustomerRecord customer;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final displayName = customer.name.trim().isEmpty
        ? 'Unnamed customer'
        : customer.name;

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
                CircleAvatar(
                  radius: 22,
                  child: Text(
                    customer.name.trim().isEmpty
                        ? '?'
                        : customer.name.trim()[0].toUpperCase(),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'Customer record',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'Customer actions',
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
            const Divider(height: 22),
            _CustomerInfoRow(
              icon: Icons.phone_outlined,
              label: 'Phone',
              value: customer.phone,
            ),
            _CustomerInfoRow(
              icon: Icons.email_outlined,
              label: 'Email',
              value: customer.email,
            ),
            _CustomerInfoRow(
              icon: Icons.person_outline,
              label: 'Gender',
              value: _customerGenderLabel(customer.gender),
            ),
            _CustomerInfoRow(
              icon: Icons.cake_outlined,
              label: 'Birthday',
              value: customer.birthday == null
                  ? ''
                  : DateFormat.yMMMd().format(customer.birthday!),
            ),
            if (customer.notes.trim().isNotEmpty) ...[
              const SizedBox(height: 7),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.notes_outlined,
                      size: 17,
                      color: scheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        customer.notes,
                        maxLines: 4,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _CustomerInfoRow extends StatelessWidget {
  const _CustomerInfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  final IconData icon;
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final display = value.trim().isEmpty ? '—' : value.trim();

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 7),
          SizedBox(
            width: 64,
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

class _CustomerEmptyState extends StatelessWidget {
  const _CustomerEmptyState({required this.hasSearch});

  final bool hasSearch;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(Icons.people_outline, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            hasSearch ? 'No matching customers' : 'No customer records yet',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            hasSearch
                ? 'Try a different name, phone, email, gender, birthday or note.'
                : 'Add a customer record when you need contact or service notes.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
  }
}

class _CustomerDialog extends StatefulWidget {
  const _CustomerDialog(this.existing);

  final CustomerRecord? existing;

  @override
  State<_CustomerDialog> createState() => _CustomerDialogState();
}

class _CustomerDialogState extends State<_CustomerDialog> {
  late final TextEditingController name;
  late final TextEditingController phone;
  late final TextEditingController email;
  late final TextEditingController notes;
  late CustomerGender gender;
  DateTime? birthday;

  @override
  void initState() {
    super.initState();
    final customer = widget.existing;
    name = TextEditingController(text: customer?.name ?? '');
    phone = TextEditingController(text: customer?.phone ?? '');
    email = TextEditingController(text: customer?.email ?? '');
    notes = TextEditingController(text: customer?.notes ?? '');
    gender = customer?.gender ?? CustomerGender.preferNotToSay;
    birthday = customer?.birthday;
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    email.dispose();
    notes.dispose();
    super.dispose();
  }

  bool get _hasInput =>
      name.text.trim().isNotEmpty ||
      phone.text.trim().isNotEmpty ||
      email.text.trim().isNotEmpty ||
      birthday != null ||
      notes.text.trim().isNotEmpty;

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _hasInput;

    return existing.name.trim() != name.text.trim() ||
        existing.phone.trim() != phone.text.trim() ||
        existing.email.trim() != email.text.trim() ||
        existing.gender != gender ||
        !_sameCustomerDate(existing.birthday, birthday) ||
        existing.notes.trim() != notes.text.trim();
  }

  bool get _canSave => _hasInput && _hasChanges;

  Future<void> _pickBirthday() async {
    final today = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate:
          birthday ?? DateTime(today.year - 18, today.month, today.day),
      firstDate: DateTime(1900),
      lastDate: DateTime(today.year, today.month, today.day),
    );
    if (picked != null && mounted) {
      setState(() => birthday = picked);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'New customer' : 'Edit customer'),
    content: SizedBox(
      width: 520,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: name,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.person_outline),
                labelText: 'Name',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.phone_outlined),
                labelText: 'Phone',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: email,
              keyboardType: TextInputType.emailAddress,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.email_outlined),
                labelText: 'Email',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<CustomerGender>(
              initialValue: gender,
              isExpanded: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.person_outline),
                labelText: 'Gender',
              ),
              items: CustomerGender.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(_customerGenderLabel(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) {
                if (value == null) return;
                setState(() => gender = value);
              },
            ),
            const SizedBox(height: 10),
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: _pickBirthday,
              child: InputDecorator(
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.cake_outlined),
                  labelText: 'Birthday',
                  suffixIcon: birthday == null
                      ? const Icon(Icons.calendar_month_outlined)
                      : IconButton(
                          tooltip: 'Clear birthday',
                          onPressed: () => setState(() => birthday = null),
                          icon: const Icon(Icons.clear),
                        ),
                ),
                child: Text(
                  birthday == null
                      ? 'Select birthday'
                      : DateFormat.yMMMMd().format(birthday!),
                ),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: notes,
              minLines: 3,
              maxLines: 5,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.notes_outlined),
                labelText: 'Notes',
                hintText: 'Optional preferences or service notes',
              ),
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
                CustomerRecord(
                  id: widget.existing?.id ?? '',
                  name: name.text.trim(),
                  phone: phone.text.trim(),
                  email: email.text.trim(),
                  gender: gender,
                  birthday: birthday,
                  notes: notes.text.trim(),
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}

String _customerGenderLabel(CustomerGender value) => switch (value) {
  CustomerGender.male => 'Male',
  CustomerGender.female => 'Female',
  CustomerGender.other => 'Other',
  CustomerGender.preferNotToSay => 'Prefer Not To Say',
};

bool _sameCustomerDate(DateTime? a, DateTime? b) {
  if (a == null || b == null) return a == b;
  return a.year == b.year && a.month == b.month && a.day == b.day;
}
