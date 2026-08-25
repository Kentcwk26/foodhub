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
        email: '',
        contact: '',
        gender: StaffGender.preferNotToSay,
        employmentType: EmploymentType.partTime,
        hourlyRateCents: 2500,
        monthlySalaryCents: 0,
      ),
      const StaffMember(
        id: '',
        name: 'Demo Cashier',
        pin: '2222',
        role: StaffRole.cashier,
        active: true,
        email: '',
        contact: '',
        gender: StaffGender.preferNotToSay,
        employmentType: EmploymentType.partTime,
        hourlyRateCents: 1800,
        monthlySalaryCents: 0,
      ),
      const StaffMember(
        id: '',
        name: 'Demo Kitchen',
        pin: '3333',
        role: StaffRole.kitchen,
        active: true,
        email: '',
        contact: '',
        gender: StaffGender.preferNotToSay,
        employmentType: EmploymentType.partTime,
        hourlyRateCents: 1800,
        monthlySalaryCents: 0,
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
    final email = staff.email.trim();
    final contact = staff.contact.trim();

    if (email.isNotEmpty &&
        !RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(email)) {
      throw StateError('Enter a valid email address.');
    }
    if (staff.hourlyRateCents < 0) {
      throw StateError('Hourly rate cannot be negative.');
    }
    if (staff.monthlySalaryCents < 0) {
      throw StateError('Monthly salary cannot be negative.');
    }
    if (staff.isPartTime && staff.hourlyRateCents <= 0) {
      throw StateError(
        'Part-time staff require an hourly rate greater than RM 0.00.',
      );
    }
    if (staff.isFullTime && staff.monthlySalaryCents <= 0) {
      throw StateError(
        'Full-time staff require a monthly salary greater than RM 0.00.',
      );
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
            current.email.trim() == email &&
            current.contact.trim() == contact &&
            current.gender == staff.gender &&
            current.employmentType == staff.employmentType &&
            current.hourlyRateCents == staff.hourlyRateCents &&
            current.monthlySalaryCents == staff.monthlySalaryCents;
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
      'email': email,
      'contact': contact,
      'gender': staff.gender.name,
      'employmentType': staff.employmentType.name,
      'hourlyRateCents': staff.isPartTime ? staff.hourlyRateCents : 0,
      'monthlySalaryCents': staff.isFullTime ? staff.monthlySalaryCents : 0,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> delete(String id) => _staff.doc(id).delete();
}
