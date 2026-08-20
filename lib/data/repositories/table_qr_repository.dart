import 'package:cloud_firestore/cloud_firestore.dart';
import 'dart:math';

import '../../domain/models/models.dart';

class TableQrRepository {
  TableQrRepository(this.db);
  final FirebaseFirestore db;

  CollectionReference<Map<String, dynamic>> get _tables =>
      db.collection('tables');
  CollectionReference<Map<String, dynamic>> get _sessions =>
      db.collection('qrSessions');

  Stream<List<RestaurantTable>> watchTables() => _tables
      .orderBy('number')
      .snapshots()
      .map((s) => s.docs.map(RestaurantTable.fromDoc).toList());

  Stream<RestaurantTable?> watchTable(String id) => _tables
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? RestaurantTable.fromDoc(d) : null);

  Future<void> seedStandardTablesIfEmpty() async {
    final existing = await _tables.limit(1).get();
    if (existing.docs.isNotEmpty) return;
    final batch = db.batch();
    for (var i = 1; i <= 12; i++) {
      final capacity = i <= 4 ? 2 : (i <= 10 ? 4 : 6);
      batch.set(_tables.doc(), {
        'number': i,
        'capacity': capacity,
        'status': TableStatus.available.name,
        'activeQrSessionId': null,
        'serviceEnabled': true,
        'createdAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
  }

  Future<String> startQrSession({
    required RestaurantTable table,
    required StaffMember staff,
  }) async {
    final tableRef = _tables.doc(table.id);
    return db.runTransaction<String>((tx) async {
      final latest = await tx.get(tableRef);
      if (!latest.exists) throw StateError('Table no longer exists.');
      final current = RestaurantTable.fromDoc(latest);
      if (!current.serviceEnabled) {
        throw StateError('This table is currently unavailable.');
      }
      final existingToken = current.activeQrSessionId;
      if (existingToken != null && existingToken.isNotEmpty) {
        final existingRef = _sessions.doc(existingToken);
        final existing = await tx.get(existingRef);
        if (existing.exists && (existing.data()?['active'] as bool? ?? false)) {
          return existingToken;
        }
      }

      final random = Random.secure();
      final token = List<int>.generate(
        32,
        (_) => random.nextInt(256),
      ).map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      tx.set(_sessions.doc(token), {
        'tableId': current.id,
        'tableNumber': current.number,
        'active': true,
        'createdByStaffId': staff.id,
        'createdByStaffName': staff.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.update(tableRef, {
        'activeQrSessionId': token,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      return token;
    });
  }

  Stream<QrSession?> watchQrSession(String token) => _sessions
      .doc(token)
      .snapshots()
      .map((d) => d.exists ? QrSession.fromDoc(d) : null);

  Future<QrSession> requireActiveSession(String token) async {
    final doc = await _sessions.doc(token).get();
    if (!doc.exists) throw StateError('QR session not found.');
    final session = QrSession.fromDoc(doc);
    if (!session.active) {
      throw StateError('This QR ordering session is closed.');
    }
    return session;
  }

  Future<void> closeQrSession(
    String token, {
    String reason = 'staff_closed',
  }) async {
    final sessionRef = _sessions.doc(token);

    await db.runTransaction((tx) async {
      // Firestore requires every transaction read to happen before any write.
      final sessionDoc = await tx.get(sessionRef);
      if (!sessionDoc.exists) return;

      final session = QrSession.fromDoc(sessionDoc);
      final tableRef = _tables.doc(session.tableId);
      final tableDoc = await tx.get(tableRef);

      tx.update(sessionRef, {
        'active': false,
        'closedAt': FieldValue.serverTimestamp(),
        'closureReason': reason,
      });

      if (tableDoc.exists && tableDoc.data()?['activeQrSessionId'] == token) {
        tx.update(tableRef, {
          'activeQrSessionId': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Future<void> updateTableDetails({
    required RestaurantTable table,
    required int number,
    required int capacity,
    required bool serviceEnabled,
  }) async {
    if (number == table.number &&
        capacity == table.capacity &&
        serviceEnabled == table.serviceEnabled) {
      return;
    }

    if (number < 1) {
      throw StateError('Table number must be at least 1.');
    }
    if (capacity < 1) {
      throw StateError('Table capacity must be at least 1.');
    }

    final duplicates = await _tables.where('number', isEqualTo: number).get();
    if (duplicates.docs.any((doc) => doc.id != table.id)) {
      throw StateError('Table $number already exists.');
    }

    if (!serviceEnabled && table.qrActive) {
      throw StateError(
        'Close the QR session before making this table unavailable.',
      );
    }

    final linkedReservations = await db
        .collection('reservations')
        .where('tableId', isEqualTo: table.id)
        .get();

    final batch = db.batch();
    batch.update(_tables.doc(table.id), {
      'number': number,
      'capacity': capacity,
      'serviceEnabled': serviceEnabled,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    for (final reservation in linkedReservations.docs) {
      final status = reservation.data()['status'] as String?;
      if (status == ReservationStatus.booked.name ||
          status == ReservationStatus.delayed.name ||
          status == ReservationStatus.seated.name) {
        batch.update(reservation.reference, {
          'tableNumber': number,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    }

    final token = table.activeQrSessionId;
    if (token != null && token.isNotEmpty) {
      batch.update(_sessions.doc(token), {'tableNumber': number});
    }

    await batch.commit();
  }
}
