import 'package:cloud_firestore/cloud_firestore.dart';

import '../../domain/models/models.dart';
import 'billing_service.dart';
import 'order_repository.dart';

class CashTransactionRepository {
  CashTransactionRepository(this.db, this.orderRepository, this.billingService);
  final FirebaseFirestore db;
  final OrderRepository orderRepository;
  final BillingService billingService;

  CollectionReference<Map<String, dynamic>> get _drawers =>
      db.collection('cashDrawerSessions');
  CollectionReference<Map<String, dynamic>> get _adjustments =>
      db.collection('cashDrawerAdjustments');
  CollectionReference<Map<String, dynamic>> get _transactions =>
      db.collection('transactions');
  CollectionReference<Map<String, dynamic>> get _orders =>
      db.collection('orders');

  Stream<CashDrawerSession?> watchOpenDrawer() => _drawers
      .where('closedAt', isNull: true)
      .limit(1)
      .snapshots()
      .map(
        (s) => s.docs.isEmpty ? null : CashDrawerSession.fromDoc(s.docs.first),
      );

  Stream<List<TransactionRecord>> watchTransactions() =>
      _transactions.snapshots().map((s) {
        final values = s.docs.map(TransactionRecord.fromDoc).toList();
        values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return values;
      });

  Stream<List<CashDrawerSession>> watchDrawerSessions() =>
      _drawers.snapshots().map((snapshot) {
        final values = snapshot.docs.map(CashDrawerSession.fromDoc).toList();
        values.sort((a, b) => b.openedAt.compareTo(a.openedAt));
        return values;
      });

  Future<CashDrawerSession?> getOpenDrawer() async {
    final snap = await _drawers.where('closedAt', isNull: true).limit(1).get();
    return snap.docs.isEmpty
        ? null
        : CashDrawerSession.fromDoc(snap.docs.first);
  }

  Future<String> openDrawer({
    required int openingFloatCents,
    required StaffMember staff,
  }) async {
    if (openingFloatCents < 0) {
      throw StateError('Opening float cannot be negative.');
    }
    final existing = await getOpenDrawer();
    if (existing != null) {
      throw StateError('A cash drawer session is already open.');
    }
    final ref = _drawers.doc();
    await ref.set({
      'openingFloatCents': openingFloatCents,
      'openedByStaffId': staff.id,
      'openedByStaffName': staff.name,
      'openedAt': FieldValue.serverTimestamp(),
      'closedAt': null,
    });
    return ref.id;
  }

  Future<void> addAdjustment({
    required int amountCents,
    required bool cashIn,
    required String reason,
    required StaffMember staff,
  }) async {
    if (amountCents <= 0) {
      throw StateError('Adjustment amount must be greater than zero.');
    }
    if (reason.trim().isEmpty) {
      throw StateError('A movement reason is required.');
    }
    final drawer = await getOpenDrawer();
    if (drawer == null) throw StateError('Open the Cash Drawer first.');
    await _adjustments.add({
      'cashDrawerSessionId': drawer.id,
      'type': cashIn ? 'cashIn' : 'cashOut',
      'amountCents': amountCents,
      'reason': reason.trim(),
      'staffId': staff.id,
      'staffName': staff.name,
      'source': 'manual',
      'createdAt': FieldValue.serverTimestamp(),
    });
  }

  Future<int> expectedCashCents(CashDrawerSession drawer) async {
    final sales = await _transactions
        .where('cashDrawerSessionId', isEqualTo: drawer.id)
        .get();
    final cashSales = sales.docs.fold<int>(0, (sum, d) {
      final data = d.data();
      if (data['paymentMethod'] != PaymentMethod.cash.name) return sum;
      final billing = Map<String, dynamic>.from(
        data['billing'] as Map? ?? const {},
      );
      return sum + ((billing['grandTotalCents'] as num?)?.round() ?? 0);
    });
    final adjustments = await _adjustments
        .where('cashDrawerSessionId', isEqualTo: drawer.id)
        .get();
    final movement = adjustments.docs.fold<int>(0, (sum, d) {
      final amount = (d.data()['amountCents'] as num?)?.round() ?? 0;
      return sum + (d.data()['type'] == 'cashIn' ? amount : -amount);
    });
    return drawer.openingFloatCents + cashSales + movement;
  }

  Future<void> closeDrawer({
    required int countedCashCents,
    required StaffMember staff,
  }) async {
    if (countedCashCents < 0) {
      throw StateError('Counted cash cannot be negative.');
    }
    final drawer = await getOpenDrawer();
    if (drawer == null) throw StateError('There is no open cash drawer.');
    final expected = await expectedCashCents(drawer);
    await _drawers.doc(drawer.id).update({
      'expectedCashCents': expected,
      'countedCashCents': countedCashCents,
      'differenceCents': countedCashCents - expected,
      'closedByStaffId': staff.id,
      'closedByStaffName': staff.name,
      'closedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<TransactionRecord> settleTable({
    required RestaurantTable table,
    required StaffMember staff,
    required RestaurantSettings settings,
    required PaymentMethod paymentMethod,
    int discountPercent = 0,
    String? discountReason,
    int? cashReceivedCents,
  }) async {
    final dineInSnap = await _orders
        .where('tableId', isEqualTo: table.id)
        .get();
    final takeawaySnap = await _orders
        .where('originTableId', isEqualTo: table.id)
        .get();

    final dineInOrders = dineInSnap.docs.map(FoodOrder.fromDoc).toList();
    final takeawayOrders = takeawaySnap.docs
        .map(FoodOrder.fromDoc)
        .where((order) => order.source == OrderSource.takeaway)
        .toList();

    bool isBlocking(FoodOrder order) => [
      OrderStatus.reviewing,
      OrderStatus.confirmed,
      OrderStatus.ready,
    ].contains(order.status);

    final hasBlocking =
        dineInOrders.any(isBlocking) || takeawayOrders.any(isBlocking);
    if (hasBlocking) {
      throw StateError(
        'All active dine-in and takeaway orders must be served before checkout.',
      );
    }

    final eligibleDineIn = dineInOrders
        .where((order) => order.status == OrderStatus.served)
        .toList();
    final eligibleTakeaway = takeawayOrders
        .where((order) => order.status == OrderStatus.served)
        .toList();

    if (eligibleDineIn.isEmpty && eligibleTakeaway.isEmpty) {
      throw StateError('There are no served unpaid orders to checkout.');
    }

    return _completeTablePayment(
      dineInOrders: eligibleDineIn,
      takeawayOrders: eligibleTakeaway,
      table: table,
      staff: staff,
      settings: settings,
      paymentMethod: paymentMethod,
      discountPercent: discountPercent,
      discountReason: discountReason,
      cashReceivedCents: cashReceivedCents,
    );
  }

  Future<TransactionRecord> _completeTablePayment({
    required List<FoodOrder> dineInOrders,
    required List<FoodOrder> takeawayOrders,
    required RestaurantTable table,
    required StaffMember staff,
    required RestaurantSettings settings,
    required PaymentMethod paymentMethod,
    required int discountPercent,
    required String? discountReason,
    required int? cashReceivedCents,
  }) async {
    var dineInSubtotal = 0;
    for (final order in dineInOrders) {
      dineInSubtotal += await orderRepository.orderSubtotalCents(order.id);
    }

    var takeawaySubtotal = 0;
    for (final order in takeawayOrders) {
      takeawaySubtotal += await orderRepository.orderSubtotalCents(order.id);
    }

    BillingSnapshot emptyBilling() => BillingSnapshot(
      subtotalCents: 0,
      discountPercent: discountPercent,
      discountCents: 0,
      serviceChargeCents: 0,
      serviceTaxCents: 0,
      takeawayChargeCents: 0,
      roundingCents: 0,
      grandTotalCents: 0,
      discountReason: discountReason,
    );

    final dineInBilling = dineInOrders.isEmpty
        ? emptyBilling()
        : billingService.calculate(
            subtotalCents: dineInSubtotal,
            settings: settings,
            takeaway: false,
            discountPercent: discountPercent,
            discountReason: discountReason,
          );

    final takeawayBilling = takeawayOrders.isEmpty
        ? emptyBilling()
        : billingService.calculate(
            subtotalCents: takeawaySubtotal,
            settings: settings,
            takeaway: true,
            discountPercent: discountPercent,
            discountReason: discountReason,
          );

    final billing = BillingSnapshot(
      subtotalCents:
          dineInBilling.subtotalCents + takeawayBilling.subtotalCents,
      discountPercent: discountPercent,
      discountCents:
          dineInBilling.discountCents + takeawayBilling.discountCents,
      serviceChargeCents: dineInBilling.serviceChargeCents,
      serviceTaxCents:
          dineInBilling.serviceTaxCents + takeawayBilling.serviceTaxCents,
      takeawayChargeCents: takeawayBilling.takeawayChargeCents,
      roundingCents:
          dineInBilling.roundingCents + takeawayBilling.roundingCents,
      grandTotalCents:
          dineInBilling.grandTotalCents + takeawayBilling.grandTotalCents,
      discountReason: discountReason,
    );

    CashDrawerSession? drawer;
    int? changeCents;
    if (paymentMethod == PaymentMethod.cash && billing.grandTotalCents > 0) {
      drawer = await getOpenDrawer();
      if (drawer == null) {
        throw StateError('Open the Cash Drawer before accepting cash.');
      }
      if (cashReceivedCents == null ||
          cashReceivedCents < billing.grandTotalCents) {
        throw StateError('Cash received is less than the amount due.');
      }
      changeCents = cashReceivedCents - billing.grandTotalCents;
    }

    final allOrders = <FoodOrder>[...dineInOrders, ...takeawayOrders];

    // Reject stale payment state if Kitchen/Takeaway changed an order after the
    // checkout screen was opened.
    for (final order in allOrders) {
      final latestDoc = await _orders.doc(order.id).get();
      if (!latestDoc.exists ||
          FoodOrder.fromDoc(latestDoc).status != OrderStatus.served) {
        throw StateError('Order state changed before payment could complete.');
      }
    }

    final transactionRef = _transactions.doc();
    final batch = db.batch();
    final orderType = dineInOrders.isNotEmpty && takeawayOrders.isNotEmpty
        ? 'dineIn+takeaway'
        : takeawayOrders.isNotEmpty
        ? 'takeaway'
        : 'dineIn';

    batch.set(transactionRef, {
      'orderIds': allOrders.map((order) => order.id).toList(),
      'orderType': orderType,
      'paymentMethod': paymentMethod.name,
      'billing': billing.toMap(),
      // Keep the component bills for reporting/audit while TransactionRecord
      // continues to expose the combined total through `billing`.
      'dineInBilling': dineInBilling.toMap(),
      'takeawayBilling': takeawayBilling.toMap(),
      'tableId': table.id,
      'tableNumber': table.number,
      'staffId': staff.id,
      'staffName': staff.name,
      'receiptProfile': ReceiptProfile.fromSettings(settings).toMap(),
      'cashReceivedCents': cashReceivedCents,
      'changeCents': changeCents,
      'cashDrawerSessionId': drawer?.id,
      'status': 'completed',
      'createdAt': FieldValue.serverTimestamp(),
    });

    for (final order in allOrders) {
      batch.update(_orders.doc(order.id), {
        'status': OrderStatus.paid.name,
        'paidAt': FieldValue.serverTimestamp(),
        'transactionId': transactionRef.id,
      });
    }

    // Payment always closes the table QR session and releases the table.
    final token = table.activeQrSessionId;
    if (token != null && token.isNotEmpty) {
      batch.update(db.collection('qrSessions').doc(token), {
        'active': false,
        'closedAt': FieldValue.serverTimestamp(),
        'closureReason': 'paid',
      });
    }

    batch.update(db.collection('tables').doc(table.id), {
      'status': TableStatus.available.name,
      'activeQrSessionId': null,
      'updatedAt': FieldValue.serverTimestamp(),
    });

    await batch.commit();

    final created = await transactionRef.get();
    return TransactionRecord.fromDoc(created);
  }

  Future<TransactionRecord> payTakeaway({
    required String orderId,
    required StaffMember staff,
    required RestaurantSettings settings,
    required PaymentMethod paymentMethod,
    int discountPercent = 0,
    String? discountReason,
    int? cashReceivedCents,
  }) async {
    final doc = await _orders.doc(orderId).get();
    if (!doc.exists) throw StateError('Takeaway order not found.');
    final order = FoodOrder.fromDoc(doc);
    if (order.source != OrderSource.takeaway ||
        order.status != OrderStatus.served) {
      throw StateError('A takeaway must be collected/served before payment.');
    }
    return _completePayment(
      orders: [order],
      staff: staff,
      settings: settings,
      paymentMethod: paymentMethod,
      discountPercent: discountPercent,
      discountReason: discountReason,
      cashReceivedCents: cashReceivedCents,
      takeaway: true,
    );
  }

  Future<TransactionRecord> _completePayment({
    required List<FoodOrder> orders,
    required StaffMember staff,
    required RestaurantSettings settings,
    required PaymentMethod paymentMethod,
    required int discountPercent,
    required String? discountReason,
    required int? cashReceivedCents,
    required bool takeaway,
    RestaurantTable? table,
  }) async {
    var subtotal = 0;
    for (final order in orders) {
      subtotal += await orderRepository.orderSubtotalCents(order.id);
    }
    final billing = billingService.calculate(
      subtotalCents: subtotal,
      settings: settings,
      takeaway: takeaway,
      discountPercent: discountPercent,
      discountReason: discountReason,
    );

    CashDrawerSession? drawer;
    int? changeCents;
    if (paymentMethod == PaymentMethod.cash && billing.grandTotalCents > 0) {
      drawer = await getOpenDrawer();
      if (drawer == null) {
        throw StateError('Open the Cash Drawer before accepting cash.');
      }
      if (cashReceivedCents == null ||
          cashReceivedCents < billing.grandTotalCents) {
        throw StateError('Cash received is less than the amount due.');
      }
      changeCents = cashReceivedCents - billing.grandTotalCents;
    }

    // Re-read order headers immediately before the batch to reject stale payment state.
    for (final order in orders) {
      final latestDoc = await _orders.doc(order.id).get();
      if (!latestDoc.exists ||
          FoodOrder.fromDoc(latestDoc).status != OrderStatus.served) {
        throw StateError('Order state changed before payment could complete.');
      }
    }

    final transactionRef = _transactions.doc();
    final batch = db.batch();
    batch.set(transactionRef, {
      'orderIds': orders.map((o) => o.id).toList(),
      'orderType': takeaway ? 'takeaway' : 'dineIn',
      'paymentMethod': paymentMethod.name,
      'billing': billing.toMap(),
      'staffId': staff.id,
      'staffName': staff.name,
      'receiptProfile': ReceiptProfile.fromSettings(settings).toMap(),
      'cashReceivedCents': cashReceivedCents,
      'changeCents': changeCents,
      'cashDrawerSessionId': drawer?.id,
      'status': 'completed',
      'createdAt': FieldValue.serverTimestamp(),
    });
    for (final order in orders) {
      batch.update(_orders.doc(order.id), {
        'status': OrderStatus.paid.name,
        'paidAt': FieldValue.serverTimestamp(),
        'transactionId': transactionRef.id,
      });
    }

    if (!takeaway && table != null) {
      final token = table.activeQrSessionId;
      if (token != null && token.isNotEmpty) {
        batch.update(db.collection('qrSessions').doc(token), {
          'active': false,
          'closedAt': FieldValue.serverTimestamp(),
          'closureReason': 'paid',
        });
      }
      batch.update(db.collection('tables').doc(table.id), {
        'status': TableStatus.available.name,
        'activeQrSessionId': null,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();

    final created = await transactionRef.get();
    return TransactionRecord.fromDoc(created);
  }
}
