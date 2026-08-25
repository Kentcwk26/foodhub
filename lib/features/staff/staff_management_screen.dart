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
      appBar: AppBar(title: const Text('Staff Management')),
      body: staffAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final query = search.text.toLowerCase().trim();
          final filtered = items.where((staff) {
            final matchesSearch =
                query.isEmpty ||
                staff.name.toLowerCase().contains(query) ||
                staff.role.name.toLowerCase().contains(query) ||
                staff.email.toLowerCase().contains(query) ||
                staff.contact.toLowerCase().contains(query) ||
                prettyEnum(staff.gender).toLowerCase().contains(query) ||
                prettyEnum(staff.employmentType).toLowerCase().contains(query);
            final matchesRole = role == null || staff.role == role;
            return matchesSearch && matchesRole;
          }).toList();

          return LayoutBuilder(
            builder: (context, constraints) {
              final horizontalPadding = constraints.maxWidth < 600
                  ? 12.0
                  : 18.0;
              const maxContentWidth = 1440.0;
              const spacing = 12.0;

              // Card sizing must use the same width as the ConstrainedBox below.
              // Using the full browser width here makes each card too wide when
              // the page itself is capped at 1440px, so only two cards can fit.
              final availableContentWidth =
                  constraints.maxWidth - (horizontalPadding * 2);
              final contentWidth = availableContentWidth > maxContentWidth
                  ? maxContentWidth
                  : availableContentWidth;
              final columns = contentWidth >= 1180
                  ? 3
                  : contentWidth >= 760
                  ? 2
                  : 1;
              final cardWidth =
                  (contentWidth - ((columns - 1) * spacing)) / columns;
              final roleFilterWidth = contentWidth < 360
                  ? 130.0
                  : contentWidth < 700
                  ? 150.0
                  : contentWidth < 1000
                  ? 220.0
                  : 340.0;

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
                        _StaffOverview(
                          items: items,
                          onSeedDefaults: items.isEmpty
                              ? () => _seedDefaults(context)
                              : null,
                        ),
                        const SizedBox(height: 16),
                        Row(
                          children: [
                            Expanded(
                              child: TextField(
                                controller: search,
                                onChanged: (_) => setState(() {}),
                                decoration: InputDecoration(
                                  prefixIcon: const Icon(Icons.search),
                                  hintText: 'Search staff',
                                  labelText: 'Name, email, contact or role',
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
                            ),
                            const SizedBox(width: 10),
                            SizedBox(
                              width: roleFilterWidth,
                              child: DropdownButtonFormField<StaffRole?>(
                                initialValue: role,
                                isExpanded: true,
                                decoration: const InputDecoration(
                                  labelText: 'Role',
                                  contentPadding: EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 16,
                                  ),
                                ),
                                selectedItemBuilder: (context) => [
                                  const Text(
                                    'All roles',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                  ...StaffRole.values.map(
                                    (value) => Text(
                                      prettyEnum(value),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                ],
                                items: [
                                  const DropdownMenuItem<StaffRole?>(
                                    value: null,
                                    child: Text('All roles'),
                                  ),
                                  ...StaffRole.values.map(
                                    (value) => DropdownMenuItem<StaffRole?>(
                                      value: value,
                                      child: Text(prettyEnum(value)),
                                    ),
                                  ),
                                ],
                                onChanged: (value) =>
                                    setState(() => role = value),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 18),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Staff Records',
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
                          _StaffEmptyState(
                            hasFilter: query.isNotEmpty || role != null,
                          )
                        else
                          Wrap(
                            spacing: spacing,
                            runSpacing: spacing,
                            children: [
                              for (final staff in filtered)
                                SizedBox(
                                  width: cardWidth,
                                  child: _StaffCard(
                                    staff: staff,
                                    onEdit: () => _edit(context, staff),
                                    onToggle: () => _toggle(context, staff),
                                    onDelete: () => _delete(context, staff),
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

  Future<void> _seedDefaults(BuildContext context) async {
    try {
      await ref.read(staffRepositoryProvider).seedDefaultsIfEmpty();
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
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
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _toggle(BuildContext context, StaffMember staff) async {
    try {
      await ref
          .read(staffRepositoryProvider)
          .save(
            StaffMember(
              id: staff.id,
              name: staff.name,
              pin: staff.pin,
              role: staff.role,
              active: !staff.active,
              email: staff.email,
              contact: staff.contact,
              gender: staff.gender,
              employmentType: staff.employmentType,
              hourlyRateCents: staff.hourlyRateCents,
              monthlySalaryCents: staff.monthlySalaryCents,
            ),
          );
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }

  Future<void> _delete(BuildContext context, StaffMember staff) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        title: const Text('Delete staff member?'),
        content: Text('Delete ${staff.name}?'),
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
      await ref.read(staffRepositoryProvider).delete(staff.id);
    } catch (e) {
      if (context.mounted) await showError(context, e);
    }
  }
}

class _StaffOverview extends StatelessWidget {
  const _StaffOverview({required this.items, required this.onSeedDefaults});

  final List<StaffMember> items;
  final VoidCallback? onSeedDefaults;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final active = items.where((staff) => staff.active).length;
    final managers = items
        .where((staff) => staff.role == StaffRole.manager)
        .length;
    final kitchen = items
        .where((staff) => staff.role == StaffRole.kitchen)
        .length;

    final metrics = [
      _StaffMetric(
        label: 'Staff',
        value: '${items.length}',
        icon: Icons.badge_outlined,
      ),
      _StaffMetric(
        label: 'Active',
        value: '$active',
        icon: Icons.check_circle_outline,
      ),
      _StaffMetric(
        label: 'Managers',
        value: '$managers',
        icon: Icons.supervisor_account_outlined,
      ),
      _StaffMetric(
        label: 'Kitchen',
        value: '$kitchen',
        icon: Icons.soup_kitchen_outlined,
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
                child: Icon(Icons.badge_outlined, color: scheme.onPrimary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Staff Overview',
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '$active of ${items.length} active',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
              if (onSeedDefaults != null)
                TextButton.icon(
                  onPressed: onSeedDefaults,
                  icon: const Icon(Icons.auto_awesome),
                  label: const Text('Seed defaults'),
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

class _StaffMetric extends StatelessWidget {
  const _StaffMetric({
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

class _StaffCard extends StatelessWidget {
  const _StaffCard({
    required this.staff,
    required this.onEdit,
    required this.onToggle,
    required this.onDelete,
  });

  final StaffMember staff;
  final VoidCallback onEdit;
  final VoidCallback onToggle;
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
                CircleAvatar(
                  radius: 22,
                  child: Text(
                    staff.name.isEmpty ? '?' : staff.name[0].toUpperCase(),
                  ),
                ),
                const SizedBox(width: 11),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        staff.name,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        prettyEnum(staff.role),
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                StatusChip(staff.active ? 'Active' : 'Inactive'),
                PopupMenuButton<String>(
                  tooltip: 'Staff actions',
                  onSelected: (value) {
                    if (value == 'edit') onEdit();
                    if (value == 'toggle') onToggle();
                    if (value == 'delete') onDelete();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(value: 'edit', child: Text('Edit')),
                    PopupMenuItem(
                      value: 'toggle',
                      child: Text(staff.active ? 'Deactivate' : 'Activate'),
                    ),
                    const PopupMenuItem(value: 'delete', child: Text('Delete')),
                  ],
                ),
              ],
            ),
            const Divider(height: 22),
            _StaffInfoRow(
              icon: Icons.work_outline,
              label: 'Employment',
              value: prettyEnum(staff.employmentType),
            ),
            _StaffInfoRow(
              icon: Icons.payments_outlined,
              label: staff.isPartTime ? 'Hourly pay' : 'Monthly pay',
              value: staff.isPartTime
                  ? '${formatMoney(staff.hourlyRateCents)}/h'
                  : '${formatMoney(staff.monthlySalaryCents)}/month',
              strong: true,
            ),
            _StaffInfoRow(
              icon: Icons.email_outlined,
              label: 'Email',
              value: staff.email.isEmpty ? '—' : staff.email,
            ),
            _StaffInfoRow(
              icon: Icons.phone_outlined,
              label: 'Contact',
              value: staff.contact.isEmpty ? '—' : staff.contact,
            ),
            _StaffInfoRow(
              icon: Icons.person_outline,
              label: 'Gender',
              value: prettyEnum(staff.gender),
            ),
            _StaffInfoRow(
              icon: Icons.pin_outlined,
              label: 'PIN',
              value: staff.pin,
            ),
            _StaffInfoRow(
              icon: Icons.admin_panel_settings_outlined,
              label: 'Access',
              value: staff.active ? 'Sign-in enabled' : 'Sign-in disabled',
            ),
          ],
        ),
      ),
    );
  }
}

class _StaffInfoRow extends StatelessWidget {
  const _StaffInfoRow({
    required this.icon,
    required this.label,
    required this.value,
    this.strong = false,
  });

  final IconData icon;
  final String label;
  final String value;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 7),
      child: Row(
        children: [
          Icon(icon, size: 16, color: scheme.onSurfaceVariant),
          const SizedBox(width: 7),
          SizedBox(
            width: 84,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: strong
                  ? const TextStyle(fontWeight: FontWeight.w800)
                  : null,
            ),
          ),
        ],
      ),
    );
  }
}

class _StaffEmptyState extends StatelessWidget {
  const _StaffEmptyState({required this.hasFilter});

  final bool hasFilter;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 52),
      child: Column(
        children: [
          Icon(Icons.badge_outlined, size: 48, color: scheme.onSurfaceVariant),
          const SizedBox(height: 12),
          Text(
            hasFilter ? 'No matching staff' : 'No staff records yet',
            style: Theme.of(
              context,
            ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
          ),
          const SizedBox(height: 4),
          Text(
            hasFilter
                ? 'Try changing the search or role filter.'
                : 'Add a staff member or seed the default staff records.',
            textAlign: TextAlign.center,
            style: TextStyle(color: scheme.onSurfaceVariant),
          ),
        ],
      ),
    );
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
  late final TextEditingController email;
  late final TextEditingController contact;
  late final TextEditingController pin;
  late final TextEditingController hourlyRate;
  late final TextEditingController monthlySalary;
  late StaffRole role;
  late StaffGender gender;
  late EmploymentType employmentType;
  late bool active;

  @override
  void initState() {
    super.initState();
    final staff = widget.existing;
    name = TextEditingController(text: staff?.name ?? '');
    email = TextEditingController(text: staff?.email ?? '');
    contact = TextEditingController(text: staff?.contact ?? '');
    pin = TextEditingController(text: staff?.pin ?? '');
    hourlyRate = TextEditingController(
      text: staff == null
          ? '0.00'
          : (staff.hourlyRateCents / 100).toStringAsFixed(2),
    );
    monthlySalary = TextEditingController(
      text: staff == null
          ? '0.00'
          : (staff.monthlySalaryCents / 100).toStringAsFixed(2),
    );
    role = staff?.role ?? StaffRole.waiter;
    gender = staff?.gender ?? StaffGender.preferNotToSay;
    employmentType = staff?.employmentType ?? EmploymentType.partTime;
    active = staff?.active ?? true;
  }

  @override
  void dispose() {
    name.dispose();
    email.dispose();
    contact.dispose();
    pin.dispose();
    hourlyRate.dispose();
    monthlySalary.dispose();
    super.dispose();
  }

  int? _moneyToCents(TextEditingController controller) {
    final parsed = double.tryParse(controller.text.trim());
    if (parsed == null || parsed < 0) return null;
    return (parsed * 100).round();
  }

  int? get _hourlyRateCents => _moneyToCents(hourlyRate);
  int? get _monthlySalaryCents => _moneyToCents(monthlySalary);

  bool get _validEmail {
    final value = email.text.trim();
    if (value.isEmpty) return true;
    return RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(value);
  }

  bool get _validPay {
    if (employmentType == EmploymentType.partTime) {
      return (_hourlyRateCents ?? 0) > 0;
    }
    return (_monthlySalaryCents ?? 0) > 0;
  }

  bool get _hasValidInput =>
      name.text.trim().isNotEmpty &&
      RegExp(r'^\d{4}$').hasMatch(pin.text.trim()) &&
      _validEmail &&
      _validPay;

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _hasValidInput;

    final nextHourly = employmentType == EmploymentType.partTime
        ? (_hourlyRateCents ?? 0)
        : 0;
    final nextMonthly = employmentType == EmploymentType.fullTime
        ? (_monthlySalaryCents ?? 0)
        : 0;

    return existing.name.trim() != name.text.trim() ||
        existing.email.trim() != email.text.trim() ||
        existing.contact.trim() != contact.text.trim() ||
        existing.pin != pin.text.trim() ||
        existing.role != role ||
        existing.gender != gender ||
        existing.employmentType != employmentType ||
        existing.active != active ||
        existing.hourlyRateCents != nextHourly ||
        existing.monthlySalaryCents != nextMonthly;
  }

  bool get _canSave => _hasValidInput && _hasChanges;

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null ? 'New staff member' : 'Edit staff member',
    ),
    content: SizedBox(
      width: 540,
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
              controller: email,
              keyboardType: TextInputType.emailAddress,
              autofillHints: const [AutofillHints.email],
              decoration: InputDecoration(
                prefixIcon: const Icon(Icons.email_outlined),
                labelText: 'Email',
                errorText: _validEmail ? null : 'Enter a valid email address',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: contact,
              keyboardType: TextInputType.phone,
              autofillHints: const [AutofillHints.telephoneNumber],
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.phone_outlined),
                labelText: 'Contact number',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: pin,
              maxLength: 4,
              keyboardType: TextInputType.number,
              obscureText: true,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.pin_outlined),
                labelText: 'Unique 4-digit PIN',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<StaffRole>(
              initialValue: role,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.badge_outlined),
                labelText: 'Role',
              ),
              items: StaffRole.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(prettyEnum(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => role = value ?? role),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<StaffGender>(
              initialValue: gender,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.wc_outlined),
                labelText: 'Gender',
              ),
              items: StaffGender.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(prettyEnum(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) => setState(() => gender = value ?? gender),
            ),
            const SizedBox(height: 10),
            DropdownButtonFormField<EmploymentType>(
              initialValue: employmentType,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.work_outline),
                labelText: 'Employment type',
              ),
              items: EmploymentType.values
                  .map(
                    (value) => DropdownMenuItem(
                      value: value,
                      child: Text(prettyEnum(value)),
                    ),
                  )
                  .toList(),
              onChanged: (value) =>
                  setState(() => employmentType = value ?? employmentType),
            ),
            const SizedBox(height: 10),
            if (employmentType == EmploymentType.partTime)
              TextField(
                controller: hourlyRate,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.payments_outlined),
                  labelText: 'Hourly pay (MYR)',
                  helperText: 'Part-time pay is calculated from hours worked.',
                  errorText: (_hourlyRateCents ?? 0) > 0
                      ? null
                      : 'Enter an hourly pay greater than RM 0.00',
                ),
                onChanged: (_) => setState(() {}),
              )
            else
              TextField(
                controller: monthlySalary,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.payments_outlined),
                  labelText: 'Monthly salary (MYR)',
                  helperText:
                      'Full-time pay is fixed and is not based on hours worked.',
                  errorText: (_monthlySalaryCents ?? 0) > 0
                      ? null
                      : 'Enter a monthly salary greater than RM 0.00',
                ),
                onChanged: (_) => setState(() {}),
              ),
            const SizedBox(height: 4),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('Active'),
              subtitle: const Text(
                'Inactive staff cannot sign in using their PIN.',
              ),
              value: active,
              onChanged: (value) => setState(() => active = value),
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
                StaffMember(
                  id: widget.existing?.id ?? '',
                  name: name.text.trim(),
                  email: email.text.trim(),
                  contact: contact.text.trim(),
                  pin: pin.text.trim(),
                  role: role,
                  gender: gender,
                  employmentType: employmentType,
                  active: active,
                  hourlyRateCents: employmentType == EmploymentType.partTime
                      ? _hourlyRateCents!
                      : 0,
                  monthlySalaryCents: employmentType == EmploymentType.fullTime
                      ? _monthlySalaryCents!
                      : 0,
                ),
              )
            : null,
        child: const Text('Save'),
      ),
    ],
  );
}
