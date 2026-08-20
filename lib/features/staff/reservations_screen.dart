import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/layout/adaptive_layout.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

Future<void> showReservationForTable(
  BuildContext context,
  WidgetRef ref, {
  required List<RestaurantTable> tables,
  required RestaurantTable table,
}) async {
  final result = await showDialog<Reservation>(
    context: context,
    builder: (_) => _ReservationDialog(
      existing: null,
      tables: tables,
      initialTableId: table.id,
    ),
  );

  if (result == null || !context.mounted) return;

  try {
    await ref.read(operationsRepositoryProvider).saveReservation(result);

    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Table ${table.number} reserved.')),
      );
    }
  } catch (e) {
    if (context.mounted) {
      await showError(context, e);
    }
  }
}

/// Opens the existing reservation editor from another staff screen.
///
/// This intentionally reuses the same reservation dialog as the Reservations
/// screen so table details and reservation management stay consistent.
Future<void> editExistingReservation(
  BuildContext context,
  WidgetRef ref, {
  required List<RestaurantTable> tables,
  required Reservation reservation,
}) async {
  final result = await showDialog<Reservation>(
    context: context,
    builder: (_) => _ReservationDialog(existing: reservation, tables: tables),
  );

  if (result == null || !context.mounted) return;

  try {
    await ref.read(operationsRepositoryProvider).saveReservation(result);

    if (!context.mounted) return;

    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Reservation updated.')));
  } catch (e) {
    if (context.mounted) {
      await showError(context, e);
    }
  }
}

/// Updates the reservation lifecycle status while preserving its details.
///
/// Choosing Delayed opens a controlled 15/30/45/60 minute delay picker. The
/// repository enforces the one-hour limit and prevents the delayed arrival time
/// from passing the configured shop closing time.
Future<void> updateReservationStatus(
  BuildContext context,
  WidgetRef ref, {
  required Reservation reservation,
  required ReservationStatus status,
}) async {
  if (reservation.status == status && status != ReservationStatus.delayed) {
    return;
  }

  try {
    if (status == ReservationStatus.delayed) {
      final delayMinutes = await _chooseDelayMinutes(
        context,
        currentMinutes: reservation.delayMinutes,
      );
      if (delayMinutes == null || !context.mounted) return;

      final settings = await ref
          .read(operationsRepositoryProvider)
          .getSettings();

      await ref
          .read(operationsRepositoryProvider)
          .delayReservation(
            reservation: reservation,
            delayMinutes: delayMinutes,
            closingTimeMinutes: settings.closingTimeMinutes,
          );
    } else {
      await ref
          .read(operationsRepositoryProvider)
          .saveReservation(
            Reservation(
              id: reservation.id,
              customerName: reservation.customerName,
              phone: reservation.phone,
              guestCount: reservation.guestCount,
              dateTime: reservation.dateTime,
              status: status,
              tableId: reservation.tableId,
              tableNumber: reservation.tableNumber,
              notes: reservation.notes,
              delayMinutes: status == ReservationStatus.booked
                  ? 0
                  : reservation.delayMinutes,
            ),
          );
    }

    if (!context.mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          status == ReservationStatus.delayed
              ? 'Reservation delay updated.'
              : 'Reservation marked ${reservationStatusLabel(status)}.',
        ),
      ),
    );
  } catch (e) {
    if (context.mounted) {
      await showError(context, e);
    }
  }
}

String reservationStatusLabel(ReservationStatus status) {
  return switch (status) {
    ReservationStatus.noShow => 'No-show',
    _ => prettyEnum(status),
  };
}

Future<int?> _chooseDelayMinutes(
  BuildContext context, {
  required int currentMinutes,
}) {
  return showDialog<int>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Delay reservation'),
      content: const Text(
        'Choose the new total delay. Reservations can be delayed by at most '
        'one hour and cannot be moved past the shop closing time.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        for (final minutes in const [15, 30, 45, 60])
          FilledButton.tonal(
            onPressed: () => Navigator.pop(context, minutes),
            child: Text(
              minutes == currentMinutes ? '$minutes min ✓' : '$minutes min',
            ),
          ),
      ],
    ),
  );
}

class ReservationsScreen extends ConsumerWidget {
  const ReservationsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final reservations = ref.watch(reservationsProvider);
    final tables = ref.watch(tablesProvider).value ?? const <RestaurantTable>[];
    return Scaffold(
      appBar: AppBar(title: const Text('Reservations')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _editReservation(context, ref, tables, null),
        icon: const Icon(Icons.add),
        label: const Text('Reservation'),
      ),
      body: reservations.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (items) {
          final active = items
              .where(
                (r) =>
                    r.status == ReservationStatus.booked ||
                    r.status == ReservationStatus.delayed ||
                    r.status == ReservationStatus.seated,
              )
              .toList();
          final history = items
              .where(
                (r) =>
                    r.status == ReservationStatus.completed ||
                    r.status == ReservationStatus.cancelled ||
                    r.status == ReservationStatus.noShow,
              )
              .toList();
          return ListView(
            padding: EdgeInsets.zero,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  context.isCompact ? 16 : 24,
                  8,
                  context.isCompact ? 16 : 24,
                  0,
                ),
                child: Text(
                  'Active',
                  style: Theme.of(context).textTheme.headlineSmall,
                ),
              ),
              Padding(
                padding: EdgeInsets.fromLTRB(
                  context.isCompact ? 16 : 24,
                  8,
                  context.isCompact ? 16 : 24,
                  0,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (active.isEmpty) const Text('No active reservations.'),
                    for (final r in active)
                      _ReservationCard(
                        r,
                        onEdit: () => _editReservation(context, ref, tables, r),
                      ),
                    const SizedBox(height: 20),
                    Text(
                      'History',
                      style: Theme.of(context).textTheme.headlineSmall,
                    ),
                    const SizedBox(height: 8),
                    if (history.isEmpty)
                      const Text('No reservation history yet.'),
                    for (final r in history)
                      _ReservationCard(
                        r,
                        onEdit: () => _editReservation(context, ref, tables, r),
                      ),
                    const SizedBox(height: 96),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _editReservation(
    BuildContext context,
    WidgetRef ref,
    List<RestaurantTable> tables,
    Reservation? existing,
  ) async {
    final result = await showDialog<Reservation>(
      context: context,
      builder: (_) => _ReservationDialog(existing: existing, tables: tables),
    );
    if (result == null || !context.mounted) return;
    try {
      await ref.read(operationsRepositoryProvider).saveReservation(result);
    } catch (e) {
      await showError(context, e);
    }
  }
}

class _ReservationCard extends ConsumerWidget {
  const _ReservationCard(this.reservation, {required this.onEdit});
  final Reservation reservation;
  final VoidCallback onEdit;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Card(
    margin: const EdgeInsets.only(bottom: 8),
    child: ListTile(
      title: Text(
        '${reservation.customerName} · ${reservation.guestCount} guest(s)',
      ),
      subtitle: Text(
        '${DateFormat.yMMMd().add_jm().format(reservation.effectiveDateTime)}'
        '${reservation.delayMinutes > 0 ? ' · +${reservation.delayMinutes} min' : ''}'
        '\n${reservation.phone}${reservation.tableNumber == null ? '' : ' · Table ${reservation.tableNumber}'}'
        '${reservation.notes.isEmpty ? '' : '\n${reservation.notes}'}',
      ),
      isThreeLine: reservation.notes.isNotEmpty,
      leading: StatusChip(reservationStatusLabel(reservation.status)),
      trailing: PopupMenuButton<String>(
        onSelected: (value) async {
          try {
            if (value == 'edit') onEdit();
            if (value == 'delete') {
              await ref
                  .read(operationsRepositoryProvider)
                  .deleteReservation(reservation.id);
            }
            if (value.startsWith('status:')) {
              final next = ReservationStatus.values.firstWhere(
                (s) => s.name == value.substring(7),
              );
              await updateReservationStatus(
                context,
                ref,
                reservation: reservation,
                status: next,
              );
            }
          } catch (e) {
            if (context.mounted) await showError(context, e);
          }
        },
        itemBuilder: (_) => [
          const PopupMenuItem(value: 'edit', child: Text('Edit')),
          for (final s in ReservationStatus.values)
            PopupMenuItem(
              value: 'status:${s.name}',
              child: Text('Mark ${reservationStatusLabel(s)}'),
            ),
          const PopupMenuItem(value: 'delete', child: Text('Delete')),
        ],
      ),
    ),
  );
}

class _ReservationDialog extends StatefulWidget {
  const _ReservationDialog({
    required this.existing,
    required this.tables,
    this.initialTableId,
  });

  final Reservation? existing;
  final List<RestaurantTable> tables;
  final String? initialTableId;

  @override
  State<_ReservationDialog> createState() => _ReservationDialogState();
}

class _ReservationDialogState extends State<_ReservationDialog> {
  late final TextEditingController name;
  late final TextEditingController phone;
  late final TextEditingController guests;
  late final TextEditingController notes;
  late DateTime dateTime;
  late ReservationStatus status;
  String? tableId;

  @override
  void initState() {
    super.initState();
    final r = widget.existing;
    name = TextEditingController(text: r?.customerName ?? '');
    phone = TextEditingController(text: r?.phone ?? '');
    guests = TextEditingController(text: '${r?.guestCount ?? 2}');
    notes = TextEditingController(text: r?.notes ?? '');
    dateTime = r?.dateTime ?? DateTime.now().add(const Duration(hours: 2));
    status = r?.status ?? ReservationStatus.booked;
    tableId = r?.tableId ?? widget.initialTableId;
  }

  @override
  void dispose() {
    name.dispose();
    phone.dispose();
    guests.dispose();
    notes.dispose();
    super.dispose();
  }

  int get _guestCount => int.tryParse(guests.text.trim()) ?? 0;

  bool get _hasValidInput {
    if (name.text.trim().isEmpty || _guestCount < 1) return false;
    final delay = widget.existing?.delayMinutes ?? 0;
    if (status == ReservationStatus.delayed && delay == 0) return false;
    if ((widget.existing == null ||
            status == ReservationStatus.booked ||
            status == ReservationStatus.delayed) &&
        !dateTime
            .add(
              Duration(
                minutes: status == ReservationStatus.delayed ? delay : 0,
              ),
            )
            .isAfter(DateTime.now())) {
      return false;
    }
    return true;
  }

  bool get _hasChanges {
    final existing = widget.existing;
    if (existing == null) return _hasValidInput;
    final selectedTable = widget.tables
        .where((t) => t.id == tableId)
        .firstOrNull;
    final nextDelay = status == ReservationStatus.delayed
        ? existing.delayMinutes
        : 0;
    return existing.customerName.trim() != name.text.trim() ||
        existing.phone.trim() != phone.text.trim() ||
        existing.guestCount != _guestCount ||
        !existing.dateTime.isAtSameMomentAs(dateTime) ||
        existing.status != status ||
        existing.tableId != selectedTable?.id ||
        existing.tableNumber != selectedTable?.number ||
        existing.notes.trim() != notes.text.trim() ||
        existing.delayMinutes != nextDelay;
  }

  bool get _canSave => _hasValidInput && _hasChanges;

  @override
  Widget build(BuildContext context) {
    final guestCount = _guestCount;
    final fitting = widget.tables
        .where((t) => t.capacity >= guestCount)
        .toList();
    return AlertDialog(
      title: Text(
        widget.existing == null ? 'New reservation' : 'Edit reservation',
      ),
      content: SizedBox(
        width: 480,
        child: SingleChildScrollView(
          child: Column(
            children: [
              TextField(
                controller: name,
                decoration: const InputDecoration(labelText: 'Customer name'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: phone,
                decoration: const InputDecoration(labelText: 'Phone'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: guests,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(labelText: 'Guest count'),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 10),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Reservation date/time'),
                subtitle: Text(DateFormat.yMMMd().add_jm().format(dateTime)),
                trailing: const Icon(Icons.edit_calendar),
                onTap: () async {
                  final d = await showDatePicker(
                    context: context,
                    firstDate: DateTime.now(),
                    lastDate: DateTime.now().add(const Duration(days: 730)),
                    initialDate: dateTime,
                  );
                  if (d == null || !context.mounted) return;
                  final t = await showTimePicker(
                    context: context,
                    initialTime: TimeOfDay.fromDateTime(dateTime),
                  );
                  if (t != null) {
                    setState(
                      () => dateTime = DateTime(
                        d.year,
                        d.month,
                        d.day,
                        t.hour,
                        t.minute,
                      ),
                    );
                  }
                },
              ),
              DropdownButtonFormField<String?>(
                initialValue: tableId,
                decoration: const InputDecoration(
                  labelText: 'Table (optional)',
                ),
                items: [
                  const DropdownMenuItem<String?>(
                    value: null,
                    child: Text('Unassigned'),
                  ),
                  ...widget.tables.map(
                    (t) => DropdownMenuItem<String?>(
                      value: t.id,
                      child: Text('Table ${t.number} · ${t.capacity} seats'),
                    ),
                  ),
                ],
                onChanged: (v) => setState(() => tableId = v),
              ),
              if (guestCount > 0 && fitting.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text(
                    'Warning: no configured table currently has enough seats for this guest count.',
                  ),
                ),
              const SizedBox(height: 10),
              DropdownButtonFormField<ReservationStatus>(
                initialValue: status,
                decoration: const InputDecoration(labelText: 'Status'),
                items: ReservationStatus.values
                    .map(
                      (s) => DropdownMenuItem(
                        value: s,
                        child: Text(reservationStatusLabel(s)),
                      ),
                    )
                    .toList(),
                onChanged: (v) => setState(() => status = v ?? status),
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
              ? () {
                  final existingDelay = widget.existing?.delayMinutes ?? 0;
                  if (status == ReservationStatus.delayed &&
                      existingDelay == 0) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Save the reservation first, then use the Delay action '
                          'to choose 15, 30, 45, or 60 minutes.',
                        ),
                      ),
                    );
                    return;
                  }

                  final table = widget.tables
                      .where((t) => t.id == tableId)
                      .firstOrNull;
                  Navigator.pop(
                    context,
                    Reservation(
                      id: widget.existing?.id ?? '',
                      customerName: name.text.trim(),
                      phone: phone.text.trim(),
                      guestCount: int.tryParse(guests.text) ?? 0,
                      dateTime: dateTime,
                      status: status,
                      tableId: table?.id,
                      tableNumber: table?.number,
                      notes: notes.text.trim(),
                      delayMinutes: status == ReservationStatus.delayed
                          ? existingDelay
                          : 0,
                    ),
                  );
                }
              : null,
          child: const Text('Save'),
        ),
      ],
    );
  }
}

extension _FirstOrNull<T> on Iterable<T> {
  T? get firstOrNull => isEmpty ? null : first;
}
