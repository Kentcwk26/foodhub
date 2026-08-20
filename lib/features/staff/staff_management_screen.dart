import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class StaffManagementScreen extends ConsumerStatefulWidget {
  const StaffManagementScreen({super.key});
  @override
  ConsumerState<StaffManagementScreen> createState() =>
      _StaffManagementScreenState();
}

class _StaffManagementScreenState extends ConsumerState<StaffManagementScreen> {
  final search = TextEditingController();
  StaffRole? role;
  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final staffAsync = ref.watch(staffProvider);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Staff Management'),
        actions: [
          TextButton.icon(
            onPressed: () async {
              try {
                await ref.read(staffRepositoryProvider).seedDefaultsIfEmpty();
              } catch (e) {
                if (context.mounted) await showError(context, e);
              }
            },
            icon: const Icon(Icons.auto_awesome),
            label: const Text('Seed defaults'),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _edit(context, null),
        icon: const Icon(Icons.person_add),
        label: const Text('Staff'),
      ),
      body: staffAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final q = search.text.toLowerCase().trim();
          final filtered = items
              .where(
                (s) =>
                    (q.isEmpty ||
                        s.name.toLowerCase().contains(q) ||
                        s.role.name.toLowerCase().contains(q)) &&
                    (role == null || s.role == role),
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
                    width: 340,
                    child: TextField(
                      controller: search,
                      onChanged: (_) => setState(() {}),
                      decoration: const InputDecoration(
                        prefixIcon: Icon(Icons.search),
                        labelText: 'Search name or role',
                      ),
                    ),
                  ),
                  SizedBox(
                    width: 200,
                    child: DropdownButtonFormField<StaffRole?>(
                      initialValue: role,
                      decoration: const InputDecoration(labelText: 'Role'),
                      items: [
                        const DropdownMenuItem<StaffRole?>(
                          value: null,
                          child: Text('All roles'),
                        ),
                        ...StaffRole.values.map(
                          (r) => DropdownMenuItem<StaffRole?>(
                            value: r,
                            child: Text(prettyEnum(r)),
                          ),
                        ),
                      ],
                      onChanged: (v) => setState(() => role = v),
                    ),
                  ),
                  Chip(label: Text('${items.length} staff')),
                  Chip(
                    label: Text(
                      '${items.where((s) => s.active).length} active',
                    ),
                  ),
                  Chip(
                    label: Text(
                      '${items.where((s) => s.role == StaffRole.manager).length} managers',
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (filtered.isEmpty) const Text('No staff records match.'),
              for (final s in filtered)
                Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: CircleAvatar(
                      child: Text(
                        s.name.isEmpty ? '?' : s.name[0].toUpperCase(),
                      ),
                    ),
                    title: Text(s.name),
                    subtitle: Text(
                      '${prettyEnum(s.role)} · ${formatMoney(s.hourlyRateCents)}/h · PIN ${s.pin}',
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        StatusChip(s.active ? 'Active' : 'Inactive'),
                        PopupMenuButton<String>(
                          onSelected: (value) async {
                            if (value == 'edit') return _edit(context, s);
                            try {
                              if (value == 'toggle') {
                                await ref
                                    .read(staffRepositoryProvider)
                                    .save(
                                      StaffMember(
                                        id: s.id,
                                        name: s.name,
                                        pin: s.pin,
                                        role: s.role,
                                        active: !s.active,
                                        hourlyRateCents: s.hourlyRateCents,
                                      ),
                                    );
                              } else if (value == 'delete') {
                                await ref
                                    .read(staffRepositoryProvider)
                                    .delete(s.id);
                              }
                            } catch (e) {
                              if (context.mounted) await showError(context, e);
                            }
                          },
                          itemBuilder: (_) => [
                            const PopupMenuItem(
                              value: 'edit',
                              child: Text('Edit'),
                            ),
                            PopupMenuItem(
                              value: 'toggle',
                              child: Text(s.active ? 'Deactivate' : 'Activate'),
                            ),
                            const PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete'),
                            ),
                          ],
                        ),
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

  Future<void> _edit(BuildContext context, StaffMember? existing) async {
    final result = await showDialog<StaffMember>(
      context: context,
      builder: (_) => _StaffDialog(existing),
    );
    if (result == null || !context.mounted) return;
    try {
      await ref.read(staffRepositoryProvider).save(result);
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _StaffDialog extends StatefulWidget {
  const _StaffDialog(this.existing);
  final StaffMember? existing;
  @override
  State<_StaffDialog> createState() => _StaffDialogState();
}

class _StaffDialogState extends State<_StaffDialog> {
  late final TextEditingController name;
  late final TextEditingController pin;
  late final TextEditingController rate;
  late StaffRole role;
  late bool active;
  @override
  void initState() {
    super.initState();
    final s = widget.existing;
    name = TextEditingController(text: s?.name ?? '');
    pin = TextEditingController(text: s?.pin ?? '');
    rate = TextEditingController(
      text: s == null ? '0.00' : (s.hourlyRateCents / 100).toStringAsFixed(2),
    );
    role = s?.role ?? StaffRole.waiter;
    active = s?.active ?? true;
  }

  @override
  void dispose() {
    name.dispose();
    pin.dispose();
    rate.dispose();
    super.dispose();
  }

  int? get _rateCents {
    final parsed = double.tryParse(rate.text.trim());
    if (parsed == null || parsed < 0) return null;
    return (parsed * 100).round();
  }

  bool get _hasValidInput =>
      name.text.trim().isNotEmpty &&
      RegExp(r'^\d{4}$').hasMatch(pin.text.trim()) &&
      _rateCents != null;

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _hasValidInput;
    return existing.name.trim() != name.text.trim() ||
        existing.pin != pin.text.trim() ||
        existing.role != role ||
        existing.active != active ||
        existing.hourlyRateCents != _rateCents;
  }

  bool get _canSave => _hasValidInput && _hasChanges;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null ? 'New staff member' : 'Edit staff member',
    ),
    content: SizedBox(
      width: 440,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          TextField(
            controller: name,
            decoration: const InputDecoration(labelText: 'Name'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: pin,
            maxLength: 4,
            keyboardType: TextInputType.number,
            obscureText: true,
            decoration: const InputDecoration(labelText: 'Unique 4-digit PIN'),
            onChanged: (_) => setState(() {}),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<StaffRole>(
            initialValue: role,
            decoration: const InputDecoration(labelText: 'Role'),
            items: StaffRole.values
                .map(
                  (r) => DropdownMenuItem(value: r, child: Text(prettyEnum(r))),
                )
                .toList(),
            onChanged: (v) => setState(() => role = v ?? role),
          ),
          const SizedBox(height: 10),
          TextField(
            controller: rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(labelText: 'Hourly rate (MYR)'),
            onChanged: (_) => setState(() {}),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text('Active'),
            value: active,
            onChanged: (v) => setState(() => active = v),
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
        onPressed: _canSave
            ? () => Navigator.pop(
                context,
                StaffMember(
                  id: widget.existing?.id ?? '',
                  name: name.text.trim(),
                  pin: pin.text.trim(),
                  role: role,
                  active: active,
                  hourlyRateCents: _rateCents!,
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}
