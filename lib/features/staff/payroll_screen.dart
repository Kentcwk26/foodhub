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
                  'FoodHub records gross-pay calculations only. Part-time pay uses hours × hourly rate. Full-time pay uses the fixed monthly salary stored on the staff profile and does not use hours worked.',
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
                  subtitle: Text(_payrollSubtitle(r)),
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

  String _payrollSubtitle(PayrollRecord record) {
    final period =
        '${DateFormat.yMMMd().format(record.periodStart)} – ${DateFormat.yMMMd().format(record.periodEnd)}';
    if (record.employmentType == EmploymentType.fullTime) {
      return '$period · Full Time · ${formatMoney(record.monthlySalaryCents)}/month fixed';
    }
    return '$period · Part Time · ${record.hoursWorked.toStringAsFixed(2)} h × ${formatMoney(record.hourlyRateCents)}/h';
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
    _applySuggestedPeriod(selected);
  }

  @override
  void dispose() {
    hours.dispose();
    super.dispose();
  }

  void _applySuggestedPeriod(StaffMember staff) {
    final now = DateTime.now();
    if (staff.isFullTime) {
      start = DateTime(now.year, now.month, 1);
      end = DateTime(
        now.year,
        now.month + 1,
        1,
      ).subtract(const Duration(days: 1));
    } else {
      start = DateTime(
        now.year,
        now.month,
        now.day,
      ).subtract(const Duration(days: 7));
      end = DateTime(now.year, now.month, now.day);
    }
  }

  double get _hoursWorked => double.tryParse(hours.text.trim()) ?? -1;

  int get _grossPayCents => selected.isPartTime
      ? (_hoursWorked < 0
            ? 0
            : (_hoursWorked * selected.hourlyRateCents).round())
      : selected.monthlySalaryCents;

  bool get _canCreate {
    if (end.isBefore(start)) return false;
    if (selected.isPartTime) {
      return _hoursWorked >= 0 && selected.hourlyRateCents > 0;
    }
    return selected.monthlySalaryCents > 0;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Create payroll record'),
      content: SizedBox(
        width: 500,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              DropdownButtonFormField<StaffMember>(
                initialValue: selected,
                decoration: const InputDecoration(labelText: 'Staff'),
                items: widget.staff
                    .map(
                      (staff) => DropdownMenuItem(
                        value: staff,
                        child: Text(_staffPayLabel(staff)),
                      ),
                    )
                    .toList(),
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    selected = value;
                    _applySuggestedPeriod(selected);
                  });
                },
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: Chip(
                  avatar: Icon(
                    selected.isPartTime
                        ? Icons.schedule_outlined
                        : Icons.work_outline,
                    size: 18,
                  ),
                  label: Text(prettyEnum(selected.employmentType)),
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Period start'),
                      subtitle: Text(DateFormat.yMd().format(start)),
                      onTap: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: start,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                        );
                        if (date != null) setState(() => start = date);
                      },
                    ),
                  ),
                  Expanded(
                    child: ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Period end'),
                      subtitle: Text(DateFormat.yMd().format(end)),
                      onTap: () async {
                        final date = await showDatePicker(
                          context: context,
                          initialDate: end,
                          firstDate: DateTime(2020),
                          lastDate: DateTime.now().add(
                            const Duration(days: 365),
                          ),
                        );
                        if (date != null) setState(() => end = date);
                      },
                    ),
                  ),
                ],
              ),
              if (selected.isPartTime) ...[
                TextField(
                  controller: hours,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: 'Hours worked',
                    helperText: '${formatMoney(selected.hourlyRateCents)}/hour',
                    errorText: _hoursWorked < 0
                        ? 'Enter a valid number of hours'
                        : null,
                  ),
                  onChanged: (_) => setState(() {}),
                ),
              ] else ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Monthly salary: ${formatMoney(selected.monthlySalaryCents)}\nHours worked are not used for full-time payroll. The selected period is stored for the record; FoodHub does not automatically prorate partial months.',
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'Gross pay: ${formatMoney(_grossPayCents)}',
                  style: const TextStyle(fontWeight: FontWeight.bold),
                ),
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
          onPressed: _canCreate
              ? () => Navigator.pop(
                  context,
                  _PayrollDraft(
                    selected,
                    start,
                    end,
                    selected.isPartTime ? _hoursWorked : 0,
                  ),
                )
              : null,
          child: const Text('Create Draft'),
        ),
      ],
    );
  }

  String _staffPayLabel(StaffMember staff) {
    if (staff.isFullTime) {
      return '${staff.name} · ${formatMoney(staff.monthlySalaryCents)}/month';
    }
    return '${staff.name} · ${formatMoney(staff.hourlyRateCents)}/h';
  }
}
