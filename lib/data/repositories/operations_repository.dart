import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/models.dart';

class DailyReport {
  const DailyReport({
    required this.totalCollectedCents,
    required this.transactionCount,
    required this.paidOrderCount,
    required this.menuSubtotalCents,
    required this.discountCents,
    required this.serviceChargeCents,
    required this.serviceTaxCents,
    required this.takeawayChargeCents,
    required this.roundingCents,
    required this.cashSalesCents,
    required this.cardSalesCents,
    required this.cashTransactionCount,
    required this.cardTransactionCount,
    required this.complimentaryCount,
    required this.closedDrawerCount,
    required this.drawerDifferenceCents,
    required this.bestSellers,
  });

  final int totalCollectedCents;
  final int transactionCount;
  final int paidOrderCount;
  final int menuSubtotalCents;
  final int discountCents;
  final int serviceChargeCents;
  final int serviceTaxCents;
  final int takeawayChargeCents;
  final int roundingCents;
  final int cashSalesCents;
  final int cardSalesCents;
  final int cashTransactionCount;
  final int cardTransactionCount;
  final int complimentaryCount;
  final int closedDrawerCount;
  final int drawerDifferenceCents;
  final List<BestSeller> bestSellers;

  int get averageTransactionCents =>
      transactionCount == 0 ? 0 : totalCollectedCents ~/ transactionCount;
}

class BestSeller {
  const BestSeller({
    required this.name,
    required this.quantity,
    required this.revenueCents,
  });
  final String name;
  final int quantity;
  final int revenueCents;
}

class OperationsRepository {
  OperationsRepository(this.db);
  final FirebaseFirestore db;

  Stream<List<Reservation>> watchReservations() {
    late StreamController<List<Reservation>> controller;
    StreamSubscription<QuerySnapshot<Map<String, dynamic>>>? subscription;
    Timer? timer;
    var latest = <Reservation>[];
    var sweeping = false;

    Future<void> process(List<Reservation> values) async {
      if (sweeping) return;
      sweeping = true;
      try {
        final now = DateTime.now();
        final overdue = values
            .where(
              (r) =>
                  (r.status == ReservationStatus.booked ||
                      r.status == ReservationStatus.delayed) &&
                  !now.isBefore(
                    r.effectiveDateTime.add(const Duration(minutes: 15)),
                  ),
            )
            .toList();

        if (overdue.isNotEmpty) {
          final batch = db.batch();
          for (final reservation in overdue) {
            batch.update(db.collection('reservations').doc(reservation.id), {
              'status': ReservationStatus.noShow.name,
              'noShowAt': FieldValue.serverTimestamp(),
              'updatedAt': FieldValue.serverTimestamp(),
            });
          }
          await batch.commit();

          // Emit the persisted state immediately instead of waiting for the
          // next Firestore event/timer tick.
          final refreshed = await db.collection('reservations').get();
          final refreshedValues =
              refreshed.docs.map(Reservation.fromDoc).toList()..sort(
                (a, b) => a.effectiveDateTime.compareTo(b.effectiveDateTime),
              );
          latest = refreshedValues;
          if (!controller.isClosed) controller.add(refreshedValues);
          return;
        }

        values.sort(
          (a, b) => a.effectiveDateTime.compareTo(b.effectiveDateTime),
        );
        latest = values;
        if (!controller.isClosed) controller.add(values);
      } catch (e, st) {
        if (!controller.isClosed) controller.addError(e, st);
      } finally {
        sweeping = false;
      }
    }

    controller = StreamController<List<Reservation>>(
      onListen: () {
        subscription = db.collection('reservations').snapshots().listen((
          snapshot,
        ) {
          final values = snapshot.docs.map(Reservation.fromDoc).toList();
          latest = values;
          process(values);
        }, onError: controller.addError);

        // Keep reservation lifecycle fresh even when Firestore itself has no
        // document changes. This makes booked/delayed reservations become
        // no-show automatically after the 15-minute grace period.
        timer = Timer.periodic(
          const Duration(minutes: 1),
          (_) => process(List<Reservation>.from(latest)),
        );
      },
      onCancel: () async {
        timer?.cancel();
        await subscription?.cancel();
      },
    );

    return controller.stream;
  }

  Future<void> saveReservation(Reservation r) async {
    final customerName = r.customerName.trim();
    final phone = r.phone.trim();
    final notes = r.notes.trim();

    if (customerName.isEmpty) {
      throw StateError('Customer name is required.');
    }
    if (r.guestCount < 1) {
      throw StateError('Guest count must be at least one.');
    }
    if (r.delayMinutes < 0 || r.delayMinutes > 60) {
      throw StateError('Reservation delay must be between 0 and 60 minutes.');
    }
    if ((r.id.isEmpty ||
            r.status == ReservationStatus.booked ||
            r.status == ReservationStatus.delayed) &&
        !r.effectiveDateTime.isAfter(DateTime.now())) {
      throw StateError('Reservation date/time must be in the future.');
    }

    final isNew = r.id.isEmpty;
    final ref = isNew
        ? db.collection('reservations').doc()
        : db.collection('reservations').doc(r.id);

    if (!isNew) {
      final currentDoc = await ref.get();
      if (currentDoc.exists) {
        final current = Reservation.fromDoc(currentDoc);
        final unchanged =
            current.customerName.trim() == customerName &&
            current.phone.trim() == phone &&
            current.guestCount == r.guestCount &&
            current.dateTime.isAtSameMomentAs(r.dateTime) &&
            current.tableId == r.tableId &&
            current.tableNumber == r.tableNumber &&
            current.status == r.status &&
            current.delayMinutes == r.delayMinutes &&
            current.notes.trim() == notes;

        if (unchanged) {
          return;
        }
      }
    }

    await ref.set({
      'customerName': customerName,
      'phone': phone,
      'guestCount': r.guestCount,
      'dateTime': Timestamp.fromDate(r.dateTime),
      'tableId': r.tableId,
      'tableNumber': r.tableNumber,
      'status': r.status.name,
      'delayMinutes': r.delayMinutes,
      'notes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> delayReservation({
    required Reservation reservation,
    required int delayMinutes,
    required int closingTimeMinutes,
  }) async {
    if (![15, 30, 45, 60].contains(delayMinutes)) {
      throw StateError('Delay must be 15, 30, 45, or 60 minutes.');
    }

    final delayedTime = reservation.dateTime.add(
      Duration(minutes: delayMinutes),
    );
    var closingTime = DateTime(
      delayedTime.year,
      delayedTime.month,
      delayedTime.day,
      closingTimeMinutes ~/ 60,
      closingTimeMinutes % 60,
    );

    // Support restaurants whose configured closing time is after midnight.
    final reservationMinutes =
        reservation.dateTime.hour * 60 + reservation.dateTime.minute;
    if (closingTimeMinutes < reservationMinutes) {
      closingTime = closingTime.add(const Duration(days: 1));
    }

    if (delayedTime.isAfter(closingTime)) {
      throw StateError(
        'The delayed reservation cannot be later than the shop closing time.',
      );
    }

    await saveReservation(
      Reservation(
        id: reservation.id,
        customerName: reservation.customerName,
        phone: reservation.phone,
        guestCount: reservation.guestCount,
        dateTime: reservation.dateTime,
        status: ReservationStatus.delayed,
        tableId: reservation.tableId,
        tableNumber: reservation.tableNumber,
        notes: reservation.notes,
        delayMinutes: delayMinutes,
      ),
    );
  }

  Future<void> deleteReservation(String id) =>
      db.collection('reservations').doc(id).delete();

  Stream<List<InventoryItem>> watchInventory() =>
      db.collection('inventoryItems').snapshots().map((s) {
        final values = s.docs.map(InventoryItem.fromDoc).toList();
        values.sort((a, b) => a.name.compareTo(b.name));
        return values;
      });

  Future<void> saveInventoryItem(InventoryItem item) async {
    final name = item.name.trim();
    final unit = item.unit.trim();

    if (name.isEmpty) {
      throw StateError('Inventory item name is required.');
    }
    if (unit.isEmpty) {
      throw StateError('Inventory unit is required.');
    }
    if (item.quantity < 0 ||
        item.lowStockThreshold < 0 ||
        item.costPerUnitCents < 0) {
      throw StateError('Inventory values cannot be negative.');
    }

    final isNew = item.id.isEmpty;
    final ref = isNew
        ? db.collection('inventoryItems').doc()
        : db.collection('inventoryItems').doc(item.id);

    if (!isNew) {
      final currentDoc = await ref.get();
      if (currentDoc.exists) {
        final current = InventoryItem.fromDoc(currentDoc);
        final unchanged =
            current.name.trim() == name &&
            current.unit.trim() == unit &&
            current.quantity == item.quantity &&
            current.lowStockThreshold == item.lowStockThreshold &&
            current.costPerUnitCents == item.costPerUnitCents;
        if (unchanged) {
          return;
        }
      }
    }

    await ref.set({
      'name': name,
      'unit': unit,
      'quantity': item.quantity,
      'lowStockThreshold': item.lowStockThreshold,
      'costPerUnitCents': item.costPerUnitCents,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteInventoryItem(String id) =>
      db.collection('inventoryItems').doc(id).delete();

  Future<void> adjustInventory({
    required InventoryItem item,
    required double quantity,
    required bool stockIn,
    required String reason,
    required StaffMember staff,
  }) async {
    if (quantity <= 0) {
      throw StateError('Adjustment quantity must be greater than zero.');
    }
    if (reason.trim().isEmpty) {
      throw StateError('A stock movement reason is required.');
    }
    final itemRef = db.collection('inventoryItems').doc(item.id);
    final movementRef = db.collection('inventoryMovements').doc();
    await db.runTransaction((tx) async {
      final latest = await tx.get(itemRef);
      if (!latest.exists) throw StateError('Inventory item no longer exists.');
      final current = InventoryItem.fromDoc(latest);
      final next = current.quantity + (stockIn ? quantity : -quantity);
      if (next < 0) throw StateError('Stock out would make quantity negative.');
      tx.update(itemRef, {
        'quantity': next,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(movementRef, {
        'inventoryItemId': item.id,
        'itemName': current.name,
        'type': stockIn ? 'stockIn' : 'stockOut',
        'quantity': quantity,
        'reason': reason.trim(),
        'staffId': staff.id,
        'staffName': staff.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<List<CustomerRecord>> watchCustomers() =>
      db.collection('customers').snapshots().map((s) {
        final values = s.docs.map(CustomerRecord.fromDoc).toList();
        values.sort((a, b) => a.name.compareTo(b.name));
        return values;
      });

  Future<void> saveCustomer(CustomerRecord c) async {
    final name = c.name.trim();
    final phone = c.phone.trim();
    final email = c.email.trim();
    final notes = c.notes.trim();

    if (name.isEmpty && phone.isEmpty && email.isEmpty && notes.isEmpty) {
      throw StateError('Enter customer details before saving.');
    }

    final isNew = c.id.isEmpty;
    final ref = isNew
        ? db.collection('customers').doc()
        : db.collection('customers').doc(c.id);

    if (!isNew) {
      final currentDoc = await ref.get();
      if (currentDoc.exists) {
        final current = CustomerRecord.fromDoc(currentDoc);
        final unchanged =
            current.name.trim() == name &&
            current.phone.trim() == phone &&
            current.email.trim() == email &&
            current.notes.trim() == notes;
        if (unchanged) {
          return;
        }
      }
    }

    await ref.set({
      'name': name,
      'phone': phone,
      'email': email,
      'notes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteCustomer(String id) =>
      db.collection('customers').doc(id).delete();

  Stream<List<PayrollRecord>> watchPayroll() =>
      db.collection('payrollRecords').snapshots().map((s) {
        final values = s.docs.map(PayrollRecord.fromDoc).toList();
        values.sort((a, b) => b.periodEnd.compareTo(a.periodEnd));
        return values;
      });

  Future<void> createPayroll({
    required StaffMember staff,
    required DateTime start,
    required DateTime end,
    required double hoursWorked,
  }) async {
    if (end.isBefore(start)) {
      throw StateError('Payroll period end cannot be before start.');
    }
    if (hoursWorked < 0) throw StateError('Hours worked cannot be negative.');
    final gross = (hoursWorked * staff.hourlyRateCents).round();
    await db.collection('payrollRecords').add({
      'staffId': staff.id,
      'staffName': staff.name,
      'periodStart': Timestamp.fromDate(start),
      'periodEnd': Timestamp.fromDate(end),
      'hoursWorked': hoursWorked,
      'hourlyRateCents': staff.hourlyRateCents,
      'grossPayCents': gross,
      'status': PayrollStatus.draft.name,
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> markPayrollPaid(String id) =>
      db.collection('payrollRecords').doc(id).update({
        'status': PayrollStatus.paid.name,
        'paidAt': FieldValue.serverTimestamp(),
      });

  Future<void> deleteDraftPayroll(PayrollRecord record) async {
    if (record.status != PayrollStatus.draft) {
      throw StateError('Only draft payroll records can be deleted.');
    }
    await db.collection('payrollRecords').doc(record.id).delete();
  }

  Stream<RestaurantSettings> watchSettings() => db
      .collection('settings')
      .doc('restaurant')
      .snapshots()
      .map(
        (d) => d.exists
            ? RestaurantSettings.fromDoc(d)
            : const RestaurantSettings(),
      );

  Future<RestaurantSettings> getSettings() async {
    final d = await db.collection('settings').doc('restaurant').get();
    return d.exists
        ? RestaurantSettings.fromDoc(d)
        : const RestaurantSettings();
  }

  Future<void> saveSettings(RestaurantSettings settings) async {
    if (settings.restaurantName.trim().isEmpty) {
      throw StateError('Restaurant name is required.');
    }

    final ref = db.collection('settings').doc('restaurant');
    final currentDoc = await ref.get();
    final current = currentDoc.exists
        ? RestaurantSettings.fromDoc(currentDoc)
        : const RestaurantSettings();

    if (_sameSettings(current, settings)) {
      return;
    }

    await ref.set({
      ...settings.toMap(),
      'updatedAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  bool _sameSettings(RestaurantSettings a, RestaurantSettings b) {
    final left = a.toMap();
    final right = b.toMap();
    if (left.length != right.length) return false;

    for (final entry in left.entries) {
      if (right[entry.key] != entry.value) {
        return false;
      }
    }
    return true;
  }

  Future<DailyReport> reportFor(DateTime day) async {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    final txSnap = await db
        .collection('transactions')
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThan: Timestamp.fromDate(end))
        .get();
    final transactions = txSnap.docs.map(TransactionRecord.fromDoc).toList();

    var total = 0;
    var subtotal = 0;
    var discounts = 0;
    var serviceCharge = 0;
    var serviceTax = 0;
    var takeawayCharge = 0;
    var rounding = 0;
    var cash = 0;
    var card = 0;
    var cashCount = 0;
    var cardCount = 0;
    var complimentary = 0;
    final paidOrderIds = <String>{};
    final itemAgg = <String, ({int qty, int revenue})>{};

    for (final tx in transactions) {
      final b = tx.billing;
      total += b.grandTotalCents;
      subtotal += b.subtotalCents;
      discounts += b.discountCents;
      serviceCharge += b.serviceChargeCents;
      serviceTax += b.serviceTaxCents;
      takeawayCharge += b.takeawayChargeCents;
      rounding += b.roundingCents;
      paidOrderIds.addAll(tx.orderIds);
      if (b.discountPercent == 100) complimentary++;
      if (tx.paymentMethod == PaymentMethod.cash) {
        cash += b.grandTotalCents;
        cashCount++;
      } else {
        card += b.grandTotalCents;
        cardCount++;
      }
    }

    for (final orderId in paidOrderIds) {
      final items = await db
          .collection('orders')
          .doc(orderId)
          .collection('items')
          .get();
      for (final doc in items.docs) {
        final item = OrderItem.fromDoc(doc);
        final old = itemAgg[item.name] ?? (qty: 0, revenue: 0);
        itemAgg[item.name] = (
          qty: old.qty + item.quantity,
          revenue: old.revenue + item.lineTotalCents,
        );
      }
    }
    final sellers =
        itemAgg.entries
            .map(
              (e) => BestSeller(
                name: e.key,
                quantity: e.value.qty,
                revenueCents: e.value.revenue,
              ),
            )
            .toList()
          ..sort((a, b) => b.quantity.compareTo(a.quantity));

    final drawerSnap = await db
        .collection('cashDrawerSessions')
        .where('closedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('closedAt', isLessThan: Timestamp.fromDate(end))
        .get();
    final drawerDifference = drawerSnap.docs.fold<int>(0, (sum, d) {
      return sum + ((d.data()['differenceCents'] as num?)?.round() ?? 0);
    });

    return DailyReport(
      totalCollectedCents: total,
      transactionCount: transactions.length,
      paidOrderCount: paidOrderIds.length,
      menuSubtotalCents: subtotal,
      discountCents: discounts,
      serviceChargeCents: serviceCharge,
      serviceTaxCents: serviceTax,
      takeawayChargeCents: takeawayCharge,
      roundingCents: rounding,
      cashSalesCents: cash,
      cardSalesCents: card,
      cashTransactionCount: cashCount,
      cardTransactionCount: cardCount,
      complimentaryCount: complimentary,
      closedDrawerCount: drawerSnap.docs.length,
      drawerDifferenceCents: drawerDifference,
      bestSellers: sellers.take(10).toList(),
    );
  }
}
