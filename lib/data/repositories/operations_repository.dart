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

  Stream<List<Supplier>> watchSuppliers() =>
      db.collection('suppliers').snapshots().map((snapshot) {
        final values = snapshot.docs.map(Supplier.fromDoc).toList();
        values.sort(
          (a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()),
        );
        return values;
      });

  Future<void> saveSupplier(Supplier supplier) async {
    final name = supplier.name.trim();
    final contactPerson = supplier.contactPerson.trim();
    final phone = supplier.phone.trim();
    final email = supplier.email.trim();
    final address = supplier.address.trim();
    final notes = supplier.notes.trim();

    if (name.isEmpty) {
      throw StateError('Supplier name is required.');
    }

    final isNew = supplier.id.isEmpty;
    final ref = isNew
        ? db.collection('suppliers').doc()
        : db.collection('suppliers').doc(supplier.id);

    if (!isNew) {
      final currentDoc = await ref.get();
      if (currentDoc.exists) {
        final current = Supplier.fromDoc(currentDoc);
        final unchanged =
            current.name.trim() == name &&
            current.contactPerson.trim() == contactPerson &&
            current.phone.trim() == phone &&
            current.email.trim() == email &&
            current.address.trim() == address &&
            current.notes.trim() == notes;

        if (unchanged) return;
      }
    }

    await ref.set({
      'name': name,
      'contactPerson': contactPerson,
      'phone': phone,
      'email': email,
      'address': address,
      'notes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  Future<void> deleteSupplier(String id) async {
    final linkedInventory = await db
        .collection('inventoryItems')
        .where('supplierId', isEqualTo: id)
        .limit(1)
        .get();

    if (linkedInventory.docs.isNotEmpty) {
      throw StateError(
        'This supplier is linked to an inventory item. '
        'Remove or change the supplier on that item first.',
      );
    }

    await db.collection('suppliers').doc(id).delete();
  }

  Stream<List<InventoryItem>> watchInventory() =>
      db.collection('inventoryItems').snapshots().map((s) {
        final values = s.docs.map(InventoryItem.fromDoc).toList();
        values.sort((a, b) => a.name.compareTo(b.name));
        return values;
      });

  Future<void> saveInventoryItem(InventoryItem item) async {
    final name = item.name.trim();
    final unit = item.unit.trim();
    final supplierId = item.supplierId?.trim();
    final normalizedSupplierId = supplierId == null || supplierId.isEmpty
        ? null
        : supplierId;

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
            current.costPerUnitCents == item.costPerUnitCents &&
            current.supplierId == normalizedSupplierId;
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
      'supplierId': normalizedSupplierId ?? FieldValue.delete(),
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
        'unit': current.unit,
        'reason': reason.trim(),
        'staffId': staff.id,
        'staffName': staff.name,
        'source': 'manual',
        'createdAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Stream<List<InventoryMovement>> watchInventoryMovements() =>
      db.collection('inventoryMovements').snapshots().map((snapshot) {
        final values = snapshot.docs.map(InventoryMovement.fromDoc).toList();
        values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return values;
      });

  Stream<List<PurchaseOrder>> watchPurchaseOrders() =>
      db.collection('purchaseOrders').snapshots().map((snapshot) {
        final values = snapshot.docs.map(PurchaseOrder.fromDoc).toList();
        values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return values;
      });

  Future<String> savePurchaseOrder({
    required PurchaseOrder order,
    required StaffMember staff,
  }) async {
    final supplierId = order.supplierId.trim();
    final supplierName = order.supplierName.trim();
    final notes = order.notes.trim();

    if (supplierId.isEmpty || supplierName.isEmpty) {
      throw StateError('Choose a supplier before saving the purchase order.');
    }
    if (order.lines.isEmpty) {
      throw StateError(
        'Add at least one inventory item to the purchase order.',
      );
    }

    final seen = <String>{};
    for (final line in order.lines) {
      if (line.inventoryItemId.trim().isEmpty) {
        throw StateError('Every purchase order line needs an inventory item.');
      }
      if (!seen.add(line.inventoryItemId)) {
        throw StateError('${line.itemName} is listed more than once.');
      }
      if (line.quantity <= 0) {
        throw StateError(
          'Purchase order quantities must be greater than zero.',
        );
      }
      if (line.unitCostCents < 0) {
        throw StateError('Purchase order unit costs cannot be negative.');
      }
    }

    final isNew = order.id.isEmpty;
    final ref = isNew
        ? db.collection('purchaseOrders').doc()
        : db.collection('purchaseOrders').doc(order.id);

    if (!isNew) {
      final currentDoc = await ref.get();
      if (!currentDoc.exists) {
        throw StateError('Purchase order no longer exists.');
      }
      final current = PurchaseOrder.fromDoc(currentDoc);
      if (current.status != PurchaseOrderStatus.draft) {
        throw StateError('Only draft purchase orders can be edited.');
      }
    }

    await ref.set({
      'supplierId': supplierId,
      'supplierName': supplierName,
      'status': PurchaseOrderStatus.draft.name,
      'lines': order.lines.map((line) => line.toMap()).toList(),
      'notes': notes,
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdByStaffId': staff.id,
      if (isNew) 'createdByStaffName': staff.name,
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    return ref.id;
  }

  Future<void> markPurchaseOrderOrdered(String id) async {
    final ref = db.collection('purchaseOrders').doc(id);
    final doc = await ref.get();
    if (!doc.exists) throw StateError('Purchase order no longer exists.');
    final order = PurchaseOrder.fromDoc(doc);
    if (order.status != PurchaseOrderStatus.draft) {
      throw StateError('Only draft purchase orders can be marked ordered.');
    }
    await ref.update({
      'status': PurchaseOrderStatus.ordered.name,
      'orderedAt': FieldValue.serverTimestamp(),
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> cancelPurchaseOrder(String id) async {
    final ref = db.collection('purchaseOrders').doc(id);
    final doc = await ref.get();
    if (!doc.exists) throw StateError('Purchase order no longer exists.');
    final order = PurchaseOrder.fromDoc(doc);
    if (order.status == PurchaseOrderStatus.received ||
        order.status == PurchaseOrderStatus.cancelled) {
      throw StateError('This purchase order can no longer be cancelled.');
    }
    await ref.update({
      'status': PurchaseOrderStatus.cancelled.name,
      'updatedAt': FieldValue.serverTimestamp(),
    });
  }

  Future<void> receivePurchaseOrder({
    required String id,
    required StaffMember staff,
  }) async {
    final orderRef = db.collection('purchaseOrders').doc(id);

    await db.runTransaction((tx) async {
      final orderDoc = await tx.get(orderRef);
      if (!orderDoc.exists) {
        throw StateError('Purchase order no longer exists.');
      }
      final order = PurchaseOrder.fromDoc(orderDoc);
      if (order.status != PurchaseOrderStatus.ordered) {
        throw StateError('Only ordered purchase orders can be received.');
      }
      if (order.lines.isEmpty) {
        throw StateError('The purchase order has no items to receive.');
      }

      final inventoryDocs =
          <
            ({
              PurchaseOrderLine line,
              DocumentReference<Map<String, dynamic>> ref,
              DocumentSnapshot<Map<String, dynamic>> doc,
            })
          >[];

      for (final line in order.lines) {
        final ref = db.collection('inventoryItems').doc(line.inventoryItemId);
        final doc = await tx.get(ref);
        if (!doc.exists) {
          throw StateError('${line.itemName} no longer exists in inventory.');
        }
        inventoryDocs.add((line: line, ref: ref, doc: doc));
      }

      for (final entry in inventoryDocs) {
        final current = InventoryItem.fromDoc(entry.doc);
        final nextQuantity = current.quantity + entry.line.quantity;
        tx.update(entry.ref, {
          'quantity': nextQuantity,
          'costPerUnitCents': entry.line.unitCostCents,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        tx.set(db.collection('inventoryMovements').doc(), {
          'inventoryItemId': current.id,
          'itemName': current.name,
          'type': 'stockIn',
          'quantity': entry.line.quantity,
          'unit': current.unit,
          'reason': 'Purchase order received',
          'staffId': staff.id,
          'staffName': staff.name,
          'supplierId': order.supplierId,
          'supplierName': order.supplierName,
          'source': 'purchaseOrder',
          'referenceId': order.id,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      tx.update(orderRef, {
        'status': PurchaseOrderStatus.received.name,
        'receivedByStaffId': staff.id,
        'receivedByStaffName': staff.name,
        'receivedAt': FieldValue.serverTimestamp(),
        'updatedAt': FieldValue.serverTimestamp(),
      });

      if (order.totalCents > 0) {
        tx.set(db.collection('expenses').doc(), {
          'category': ExpenseCategory.ingredients.name,
          'amountCents': order.totalCents,
          'paymentMethod': ExpensePaymentMethod.other.name,
          'description': 'Purchase order ${order.id}',
          'incurredAt': FieldValue.serverTimestamp(),
          'supplierId': order.supplierId,
          'supplierName': order.supplierName,
          'staffId': staff.id,
          'staffName': staff.name,
          'source': 'purchaseOrder',
          'referenceId': order.id,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }
    });
  }

  Stream<List<ExpenseRecord>> watchExpenses() =>
      db.collection('expenses').snapshots().map((snapshot) {
        final values = snapshot.docs.map(ExpenseRecord.fromDoc).toList();
        values.sort((a, b) => b.incurredAt.compareTo(a.incurredAt));
        return values;
      });

  Future<String> saveExpense({
    required ExpenseRecord expense,
    required StaffMember staff,
  }) async {
    if (expense.amountCents <= 0) {
      throw StateError('Expense amount must be greater than zero.');
    }

    final description = expense.description.trim();
    if (description.isEmpty) {
      throw StateError('Expense description is required.');
    }

    final isNew = expense.id.isEmpty;
    final expenseRef = isNew
        ? db.collection('expenses').doc()
        : db.collection('expenses').doc(expense.id);

    ExpenseRecord? current;
    if (!isNew) {
      final currentDoc = await expenseRef.get();
      if (!currentDoc.exists) throw StateError('Expense no longer exists.');
      current = ExpenseRecord.fromDoc(currentDoc);

      if (current.source == 'purchaseOrder') {
        throw StateError('Purchase order expenses are read-only.');
      }
    }

    final nextUsesDrawer =
        expense.paymentMethod == ExpensePaymentMethod.cashDrawer;
    final currentUsesDrawer =
        current?.paymentMethod == ExpensePaymentMethod.cashDrawer;

    CashDrawerSession? targetDrawer;
    DocumentReference<Map<String, dynamic>>? targetAdjustmentRef;
    var reusingExistingAdjustment = false;

    if (nextUsesDrawer) {
      if (currentUsesDrawer &&
          current?.cashDrawerSessionId?.trim().isNotEmpty == true &&
          current?.cashDrawerAdjustmentId?.trim().isNotEmpty == true) {
        final drawerDoc = await db
            .collection('cashDrawerSessions')
            .doc(current!.cashDrawerSessionId!)
            .get();

        if (!drawerDoc.exists) {
          throw StateError(
            'The cash drawer linked to this expense no longer exists.',
          );
        }

        targetDrawer = CashDrawerSession.fromDoc(drawerDoc);
        if (!targetDrawer.isOpen) {
          throw StateError(
            'This expense belongs to a closed cash drawer and can no longer '
            'be changed. Create a correction expense instead.',
          );
        }

        targetAdjustmentRef = db
            .collection('cashDrawerAdjustments')
            .doc(current.cashDrawerAdjustmentId!);
        reusingExistingAdjustment = true;
      } else {
        final drawerSnap = await db
            .collection('cashDrawerSessions')
            .where('closedAt', isNull: true)
            .limit(1)
            .get();

        if (drawerSnap.docs.isEmpty) {
          throw StateError(
            'Open the Cash Drawer before recording a Cash Drawer expense.',
          );
        }

        targetDrawer = CashDrawerSession.fromDoc(drawerSnap.docs.first);
        targetAdjustmentRef = db.collection('cashDrawerAdjustments').doc();
      }
    }

    if (!nextUsesDrawer &&
        currentUsesDrawer &&
        current?.cashDrawerSessionId?.trim().isNotEmpty == true) {
      final drawerDoc = await db
          .collection('cashDrawerSessions')
          .doc(current!.cashDrawerSessionId!)
          .get();

      if (!drawerDoc.exists) {
        throw StateError(
          'The cash drawer linked to this expense no longer exists.',
        );
      }

      final drawer = CashDrawerSession.fromDoc(drawerDoc);
      if (!drawer.isOpen) {
        throw StateError(
          'This expense belongs to a closed cash drawer and can no longer '
          'be changed. Create a correction expense instead.',
        );
      }
    }

    final batch = db.batch();

    if (currentUsesDrawer &&
        !nextUsesDrawer &&
        current?.cashDrawerAdjustmentId?.trim().isNotEmpty == true) {
      batch.delete(
        db
            .collection('cashDrawerAdjustments')
            .doc(current!.cashDrawerAdjustmentId!),
      );
    }

    if (nextUsesDrawer) {
      batch.set(targetAdjustmentRef!, {
        'cashDrawerSessionId': targetDrawer!.id,
        'type': 'cashOut',
        'amountCents': expense.amountCents,
        'reason': 'Expense · $description',
        'staffId': staff.id,
        'staffName': staff.name,
        'source': 'expense',
        'referenceId': expenseRef.id,
        if (reusingExistingAdjustment)
          'updatedAt': FieldValue.serverTimestamp()
        else
          'createdAt': FieldValue.serverTimestamp(),
      }, SetOptions(merge: true));
    }

    batch.set(expenseRef, {
      'category': expense.category.name,
      'amountCents': expense.amountCents,
      'paymentMethod': expense.paymentMethod.name,
      'description': description,
      'incurredAt': Timestamp.fromDate(expense.incurredAt),
      'supplierId': expense.supplierId?.trim().isNotEmpty == true
          ? expense.supplierId!.trim()
          : FieldValue.delete(),
      'supplierName': expense.supplierName?.trim().isNotEmpty == true
          ? expense.supplierName!.trim()
          : FieldValue.delete(),
      'staffId': staff.id,
      'staffName': staff.name,
      'source': expense.source?.trim().isNotEmpty == true
          ? expense.source!.trim()
          : 'manual',
      if (expense.referenceId?.trim().isNotEmpty == true)
        'referenceId': expense.referenceId!.trim()
      else
        'referenceId': FieldValue.delete(),
      if (nextUsesDrawer) ...{
        'cashDrawerSessionId': targetDrawer!.id,
        'cashDrawerAdjustmentId': targetAdjustmentRef!.id,
      } else ...{
        'cashDrawerSessionId': FieldValue.delete(),
        'cashDrawerAdjustmentId': FieldValue.delete(),
      },
      'updatedAt': FieldValue.serverTimestamp(),
      if (isNew) 'createdAt': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));

    await batch.commit();
    return expenseRef.id;
  }

  Future<void> deleteExpense(String id) async {
    final expenseRef = db.collection('expenses').doc(id);
    final doc = await expenseRef.get();
    if (!doc.exists) return;

    final expense = ExpenseRecord.fromDoc(doc);
    if (expense.source == 'purchaseOrder') {
      throw StateError('Purchase order expenses are read-only.');
    }

    final usesDrawer =
        expense.paymentMethod == ExpensePaymentMethod.cashDrawer &&
        expense.cashDrawerSessionId?.trim().isNotEmpty == true;

    if (!usesDrawer) {
      await expenseRef.delete();
      return;
    }

    final drawerDoc = await db
        .collection('cashDrawerSessions')
        .doc(expense.cashDrawerSessionId!)
        .get();

    if (!drawerDoc.exists) {
      throw StateError(
        'The cash drawer linked to this expense no longer exists.',
      );
    }

    final drawer = CashDrawerSession.fromDoc(drawerDoc);
    if (!drawer.isOpen) {
      throw StateError(
        'This expense belongs to a closed cash drawer and cannot be deleted. '
        'Create a correction expense instead.',
      );
    }

    final batch = db.batch();
    batch.delete(expenseRef);

    if (expense.cashDrawerAdjustmentId?.trim().isNotEmpty == true) {
      batch.delete(
        db
            .collection('cashDrawerAdjustments')
            .doc(expense.cashDrawerAdjustmentId!),
      );
    }

    await batch.commit();
  }

  Stream<List<WasteRecord>> watchWasteRecords() =>
      db.collection('wasteRecords').snapshots().map((snapshot) {
        final values = snapshot.docs.map(WasteRecord.fromDoc).toList();
        values.sort((a, b) => b.createdAt.compareTo(a.createdAt));
        return values;
      });

  Future<void> recordWaste({
    required InventoryItem item,
    required double quantity,
    required WasteReason reason,
    required String notes,
    required StaffMember staff,
  }) async {
    if (quantity <= 0) {
      throw StateError('Waste quantity must be greater than zero.');
    }

    final itemRef = db.collection('inventoryItems').doc(item.id);
    final wasteRef = db.collection('wasteRecords').doc();
    final movementRef = db.collection('inventoryMovements').doc();

    await db.runTransaction((tx) async {
      final itemDoc = await tx.get(itemRef);
      if (!itemDoc.exists) {
        throw StateError('Inventory item no longer exists.');
      }
      final current = InventoryItem.fromDoc(itemDoc);
      final next = current.quantity - quantity;
      if (next < 0) {
        throw StateError('Waste quantity is greater than stock on hand.');
      }

      tx.update(itemRef, {
        'quantity': next,
        'updatedAt': FieldValue.serverTimestamp(),
      });
      tx.set(wasteRef, {
        'inventoryItemId': current.id,
        'itemName': current.name,
        'unit': current.unit,
        'quantity': quantity,
        'reason': reason.name,
        'notes': notes.trim(),
        'unitCostCents': current.costPerUnitCents,
        'staffId': staff.id,
        'staffName': staff.name,
        'createdAt': FieldValue.serverTimestamp(),
      });
      tx.set(movementRef, {
        'inventoryItemId': current.id,
        'itemName': current.name,
        'type': 'waste',
        'quantity': quantity,
        'unit': current.unit,
        'reason': reason.name,
        'staffId': staff.id,
        'staffName': staff.name,
        'source': 'waste',
        'referenceId': wasteRef.id,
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
    final birthday = c.birthday == null
        ? null
        : DateTime(c.birthday!.year, c.birthday!.month, c.birthday!.day);

    if (name.isEmpty &&
        phone.isEmpty &&
        email.isEmpty &&
        birthday == null &&
        notes.isEmpty) {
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
        final currentBirthday = current.birthday == null
            ? null
            : DateTime(
                current.birthday!.year,
                current.birthday!.month,
                current.birthday!.day,
              );
        final unchanged =
            current.name.trim() == name &&
            current.phone.trim() == phone &&
            current.email.trim() == email &&
            current.gender == c.gender &&
            currentBirthday == birthday &&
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
      'gender': c.gender.name,
      'birthday': birthday == null ? null : Timestamp.fromDate(birthday),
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
    double hoursWorked = 0,
  }) async {
    if (end.isBefore(start)) {
      throw StateError('Payroll period end cannot be before start.');
    }

    if (staff.isPartTime) {
      if (hoursWorked < 0) {
        throw StateError('Hours worked cannot be negative.');
      }
      if (staff.hourlyRateCents <= 0) {
        throw StateError('Part-time staff require a valid hourly rate.');
      }
    } else if (staff.monthlySalaryCents <= 0) {
      throw StateError('Full-time staff require a valid monthly salary.');
    }

    final storedHours = staff.isPartTime ? hoursWorked : 0.0;
    final gross = staff.isPartTime
        ? (storedHours * staff.hourlyRateCents).round()
        : staff.monthlySalaryCents;

    await db.collection('payrollRecords').add({
      'staffId': staff.id,
      'staffName': staff.name,
      'periodStart': Timestamp.fromDate(start),
      'periodEnd': Timestamp.fromDate(end),
      'employmentType': staff.employmentType.name,
      'hoursWorked': storedHours,
      'hourlyRateCents': staff.isPartTime ? staff.hourlyRateCents : 0,
      'monthlySalaryCents': staff.isFullTime ? staff.monthlySalaryCents : 0,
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

  Future<DailyReport> reportFor(DateTime day) {
    final start = DateTime(day.year, day.month, day.day);
    final end = start.add(const Duration(days: 1));
    return reportForRange(start: start, endExclusive: end);
  }

  Future<DailyReport> reportForRange({
    required DateTime start,
    required DateTime endExclusive,
  }) async {
    if (!endExclusive.isAfter(start)) {
      throw ArgumentError('Report end must be after report start.');
    }

    final txSnap = await db
        .collection('transactions')
        .where('createdAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('createdAt', isLessThan: Timestamp.fromDate(endExclusive))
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

    // Range reports can include many paid orders. Read item subcollections in
    // small concurrent batches instead of one-by-one so month/4-week reports
    // remain responsive without firing an unbounded number of requests.
    final orderIds = paidOrderIds.toList();
    const itemReadBatchSize = 20;
    for (var i = 0; i < orderIds.length; i += itemReadBatchSize) {
      final batchEnd = i + itemReadBatchSize < orderIds.length
          ? i + itemReadBatchSize
          : orderIds.length;
      final batchIds = orderIds.sublist(i, batchEnd);
      final itemSnapshots = await Future.wait(
        batchIds.map(
          (orderId) =>
              db.collection('orders').doc(orderId).collection('items').get(),
        ),
      );

      for (final items in itemSnapshots) {
        for (final doc in items.docs) {
          final item = OrderItem.fromDoc(doc);
          final old = itemAgg[item.name] ?? (qty: 0, revenue: 0);
          itemAgg[item.name] = (
            qty: old.qty + item.quantity,
            revenue: old.revenue + item.lineTotalCents,
          );
        }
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
          ..sort((a, b) {
            final byQuantity = b.quantity.compareTo(a.quantity);
            if (byQuantity != 0) return byQuantity;
            return b.revenueCents.compareTo(a.revenueCents);
          });

    final drawerSnap = await db
        .collection('cashDrawerSessions')
        .where('closedAt', isGreaterThanOrEqualTo: Timestamp.fromDate(start))
        .where('closedAt', isLessThan: Timestamp.fromDate(endExclusive))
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
