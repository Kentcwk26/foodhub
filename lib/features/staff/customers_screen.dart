import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.person_add_alt),
        label: const Text('Customer'),
      ),
      body: customers.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final q = search.text.trim().toLowerCase();
          final filtered = items
              .where(
                (c) => [
                  c.name,
                  c.phone,
                  c.email,
                  c.notes,
                ].any((v) => v.toLowerCase().contains(q)),
              )
              .toList();
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  SizedBox(
                    width: 380,
                    child: TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Search name, phone, email or notes',
                      ),
                    ),
                  ),
                  Chip(label: Text('${items.length} records')),
                  Chip(
                    label: Text(
                      '${items.where((c) => c.phone.isNotEmpty).length} with phone',
                    ),
                  ),
                  Chip(
                    label: Text(
                      '${items.where((c) => c.email.isNotEmpty).length} with email',
                    ),
                  ),
                  Chip(
                    label: Text(
                      '${items.where((c) => c.notes.isNotEmpty).length} with notes',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty) const Text('No customer records match.'),
              for (final c in filtered)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: const CircleAvatar(
                      child: Icon(Icons.person_outline),
                    ),
                    title: Text(c.name),
                    subtitle: Text(
                      [
                        if (c.phone.isNotEmpty) c.phone,
                        if (c.email.isNotEmpty) c.email,
                        if (c.notes.isNotEmpty) c.notes,
                      ].join('\n'),
                    ),
                    trailing: PopupMenuButton<String>(
                      onSelected: (value) async {
                        if (value == 'edit') return _edit(context, c);
                        if (value == 'delete') {
                          try {
                            await ref
                                .read(operationsRepositoryProvider)
                                .deleteCustomer(c.id);
                          } catch (e) {
                            if (context.mounted) await showError(context, e);
                          }
                        }
                      },
                      itemBuilder: (_) => const [
                        PopupMenuItem(value: 'edit', child: Text('Edit')),
                        PopupMenuItem(value: 'delete', child: Text('Delete')),
                      ],
                    ),
                  ),
                ),
            ],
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
      await showError(context, e);
    }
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
  @override
  void initState() {
    super.initState();
    final c = widget.existing;
    name = TextEditingController(text: c?.name ?? '');
    phone = TextEditingController(text: c?.phone ?? '');
    email = TextEditingController(text: c?.email ?? '');
    notes = TextEditingController(text: c?.notes ?? '');
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    email.dispose();
    notes.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.existing == null ? 'New customer' : 'Edit customer'),
    content: SizedBox(
      width: 460,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Name'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: phone,
            decoration: const InputDecoration(labelText: 'Phone'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: email,
            keyboardType: TextInputType.emailAddress,
            decoration: const InputDecoration(labelText: 'Email'),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: notes,
            maxLines: 3,
            decoration: const InputDecoration(labelText: 'Notes'),
          ),
        ],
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
          CustomerRecord(
            id: widget.existing?.id ?? '',
            name: name.text.trim(),
            phone: phone.text.trim(),
            email: email.text.trim(),
            notes: notes.text.trim(),
          ),
        ),
        child: const Text('Save'),
      ),
    ],
  );
}
