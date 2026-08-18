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

  Stream<List<Reservation>> watchReservations() =>
      db.collection('reservations').snapshots().map((s) {
        final values = s.docs.map(Reservation.fromDoc).toList();
        values.sort((a, b) => a.dateTime.compareTo(b.dateTime));
        return values;
      });

  Future<void> saveReservation(Reservation r) async {
    if ((r.id.isEmpty || r.status == ReservationStatus.booked) &&
        !r.dateTime.isAfter(DateTime.now())) {
      throw StateError('Reservation date/time must be in the future.');
    }
    if (r.guestCount < 1) throw StateError('Guest count must be at least one.');
    final ref = r.id.isEmpty
        ? db.collection('reservations').doc()
        : db.collection('reservations').doc(r.id);
    await ref.set({
      'customerName': r.customerName.trim(),
      'phone': r.phone.trim(),
      'guestCount': r.guestCount,
      'dateTime': Timestamp.fromDate(r.dateTime),
      'tableId': r.tableId,
      'tableNumber': r.tableNumber,
      'status': r.status.name,
      'notes': r.notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (r.id.isEmpty) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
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
    if (item.quantity < 0 ||
        item.lowStockThreshold < 0 ||
        item.costPerUnitCents < 0) {
      throw StateError('Inventory values cannot be negative.');
    }
    final ref = item.id.isEmpty
        ? db.collection('inventoryItems').doc()
        : db.collection('inventoryItems').doc(item.id);
    await ref.set({
      'name': item.name.trim(),
      'unit': item.unit.trim(),
      'quantity': item.quantity,
      'lowStockThreshold': item.lowStockThreshold,
      'costPerUnitCents': item.costPerUnitCents,
      'updatedAt': FieldValue.serverTimestamp(),
      if (item.id.isEmpty) 'createdAt': FieldValue.serverTimestamp(),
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
    if (quantity <= 0)
      throw StateError('Adjustment quantity must be greater than zero.');
    if (reason.trim().isEmpty)
      throw StateError('A stock movement reason is required.');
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
    final ref = c.id.isEmpty
        ? db.collection('customers').doc()
        : db.collection('customers').doc(c.id);
    await ref.set({
      'name': c.name.trim(),
      'phone': c.phone.trim(),
      'email': c.email.trim(),
      'notes': c.notes.trim(),
      'updatedAt': FieldValue.serverTimestamp(),
      if (c.id.isEmpty) 'createdAt': FieldValue.serverTimestamp(),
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
    if (end.isBefore(start))
      throw StateError('Payroll period end cannot be before start.');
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
    if (record.status != PayrollStatus.draft)
      throw StateError('Only draft payroll records can be deleted.');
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

  Future<void> saveSettings(RestaurantSettings settings) =>
      db.collection('settings').doc('restaurant').set({
        ...settings.toMap(),
        'updatedAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));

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
