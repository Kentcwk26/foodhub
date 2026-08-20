import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class PayrollScreen extends ConsumerWidget {
  const PayrollScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payroll = ref.watch(payrollProvider);
    final staff = ref.watch(staffProvider).value ?? const <StaffMember>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Payroll')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: staff.isEmpty ? null : () => _create(context, ref, staff),
        icon: const Icon(Icons.add),
        label: const Text('Payroll record'),
      ),
      body: payroll.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (records) => ListView(
          padding: const EdgeInsets.all(16),
          children: [
            const Card(
              child: Padding(
                padding: EdgeInsets.all(14),
                child: Text(
                  'FoodHub records gross-pay calculations only. It does not transfer salary or connect to banking.',
                ),
              ),
            ),
            const SizedBox(height: 12),
            if (records.isEmpty) const Text('No payroll records.'),
            for (final r in records)
              Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  title: Text(
                    '${r.staffName} · ${formatMoney(r.grossPayCents)}',
                  ),
                  subtitle: Text(
                    '${DateFormat.yMMMd().format(r.periodStart)} – ${DateFormat.yMMMd().format(r.periodEnd)} · ${r.hoursWorked.toStringAsFixed(2)} h × ${formatMoney(r.hourlyRateCents)}/h',
                  ),
                  leading: StatusChip(prettyEnum(r.status)),
                  trailing: r.status == PayrollStatus.draft
                      ? PopupMenuButton<String>(
                          onSelected: (value) async {
                            try {
                              if (value == 'paid') {
                                await ref
                                    .read(operationsRepositoryProvider)
                                    .markPayrollPaid(r.id);
                              }
                              if (value == 'delete') {
                                await ref
                                    .read(operationsRepositoryProvider)
                                    .deleteDraftPayroll(r);
                              }
                            } catch (e) {
                              if (context.mounted) await showError(context, e);
                            }
                          },
                          itemBuilder: (_) => const [
                            PopupMenuItem(
                              value: 'paid',
                              child: Text('Mark Paid'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text('Delete draft'),
                            ),
                          ],
                        )
                      : const Icon(Icons.check_circle_outline),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _create(
    BuildContext context,
    WidgetRef ref,
    List<StaffMember> staff,
  ) async {
    final draft = await showDialog<_PayrollDraft>(
      context: context,
      builder: (_) => _PayrollDialog(staff),
    );
    if (draft == null || !context.mounted) return;
    try {
      await ref
          .read(operationsRepositoryProvider)
          .createPayroll(
            staff: draft.staff,
            start: draft.start,
            end: draft.end,
            hoursWorked: draft.hours,
          );
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _PayrollDraft {
  const _PayrollDraft(this.staff, this.start, this.end, this.hours);
  final StaffMember staff;
  final DateTime start;
  final DateTime end;
  final double hours;
}

class _PayrollDialog extends StatefulWidget {
  const _PayrollDialog(this.staff);
  final List<StaffMember> staff;
  @override
  State<_PayrollDialog> createState() => _PayrollDialogState();
}

class _PayrollDialogState extends State<_PayrollDialog> {
  late StaffMember selected;
  DateTime start = DateTime.now().subtract(const Duration(days: 7));
  DateTime end = DateTime.now();
  final hours = TextEditingController(text: '40');
  @override
  void initState() {
    super.initState();
    selected = widget.staff.first;
  }

  @override
  void dispose() {
    hours.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final h = double.tryParse(hours.text) ?? 0;
    final gross = (h * selected.hourlyRateCents).round();
    return AlertDialog(
      title: const Text('Create payroll record'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            DropdownButtonFormField<StaffMember>(
              initialValue: selected,
              decoration: const InputDecoration(labelText: 'Staff'),
              items: widget.staff
                  .map(
                    (s) => DropdownMenuItem(
                      value: s,
                      child: Text(
                        '${s.name} · ${formatMoney(s.hourlyRateCents)}/h',
                      ),
                    ),
                  )
                  .toList(),
              onChanged: (v) => setState(() => selected = v ?? selected),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Period start'),
                    subtitle: Text(DateFormat.yMd().format(start)),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: start,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (d != null) setState(() => start = d);
                    },
                  ),
                ),
                Expanded(
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Period end'),
                    subtitle: Text(DateFormat.yMd().format(end)),
                    onTap: () async {
                      final d = await showDatePicker(
                        context: context,
                        initialDate: end,
                        firstDate: DateTime(2020),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (d != null) setState(() => end = d);
                    },
                  ),
                ),
              ],
            ),
            TextField(
              controller: hours,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(labelText: 'Hours worked'),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Gross pay: ${formatMoney(gross)}',
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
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
          onPressed: () =>
              Navigator.pop(context, _PayrollDraft(selected, start, end, h)),
          child: const Text('Create Draft'),
        ),
      ],
    );
  }
}
