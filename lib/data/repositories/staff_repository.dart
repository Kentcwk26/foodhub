import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/models.dart';

class StaffRepository {
  StaffRepository(this.db);
  final FirebaseFirestore db;

  CollectionReference<Map<String, dynamic>> get _staff =>
      db.collection('staff');

  Stream<List<StaffMember>> watchStaff() => _staff
      .orderBy('name')
      .snapshots()
      .map((s) => s.docs.map(StaffMember.fromDoc).toList());

  Future<StaffMember?> loginWithPin(String pin) async {
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) return null;
    final snap = await _staff.where('pin', isEqualTo: pin).limit(2).get();
    if (snap.docs.length != 1) return null;
    final staff = StaffMember.fromDoc(snap.docs.single);
    return staff.active ? staff : null;
  }

  Future<void> seedDefaultsIfEmpty() async {
    final existing = await _staff.limit(1).get();
    if (existing.docs.isNotEmpty) return;
    final batch = db.batch();
    final defaults = <StaffMember>[
      const StaffMember(
        id: '',
        name: 'Demo Manager',
        pin: '1111',
        role: StaffRole.manager,
        active: true,
        hourlyRateCents: 2500,
      ),
      const StaffMember(
        id: '',
        name: 'Demo Cashier',
        pin: '2222',
        role: StaffRole.cashier,
        active: true,
        hourlyRateCents: 1800,
      ),
      const StaffMember(
        id: '',
        name: 'Demo Kitchen',
        pin: '3333',
        role: StaffRole.kitchen,
        active: true,
        hourlyRateCents: 1800,
      ),
    ];
    for (final item in defaults) {
      batch.set(_staff.doc(), {
        ...item.toMap(),
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<void> save(StaffMember staff) async {
    final name = staff.name.trim();
    final pin = staff.pin.trim();

    if (name.isEmpty) {
      throw StateError('Staff name is required.');
    }
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) {
      throw StateError('PIN must contain exactly four digits.');
    }
    if (staff.hourlyRateCents < 0) {
      throw StateError('Hourly rate cannot be negative.');
    }

    final isNew = staff.id.isEmpty;
    final ref = isNew ? _staff.doc() : _staff.doc(staff.id);

    if (!isNew) {
      final currentDoc = await ref.get();
      if (currentDoc.exists) {
        final current = StaffMember.fromDoc(currentDoc);
        final unchanged =
            current.name.trim() == name &&
            current.pin == pin &&
            current.role == staff.role &&
            current.active == staff.active &&
            current.hourlyRateCents == staff.hourlyRateCents;
        if (unchanged) {
          return;
        }
      }
    }

    final duplicate = await _staff.where('pin', isEqualTo: pin).get();
    final conflict = duplicate.docs.any((d) => d.id != staff.id);
    if (conflict) {
      throw StateError('That PIN is already assigned to another staff member.');
    }

    await ref.set({
      'name': name,
      'pin': pin,
      'role': staff.role.name,
      'active': staff.active,
      'hourlyRateCents': staff.hourlyRateCents,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> delete(String id) => _staff.doc(id).delete();
}
