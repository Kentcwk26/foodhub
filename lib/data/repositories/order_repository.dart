import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/models/models.dart';
import 'table_qr_repository.dart';

class OrderRepository {
  OrderRepository(this.db, this.auth, this.qrRepository);
  final FirebaseFirestore db;
  final FirebaseAuth auth;
  final TableQrRepository qrRepository;

  CollectionReference<Map<String, dynamic>> get _orders =>
      db.collection('orders');
  CollectionReference<Map<String, dynamic>> get _menu =>
      db.collection('menuItems');

  Stream<FoodOrder?> watchOrder(String id) => _orders
      .doc(id)
      .snapshots()
      .map((d) => d.exists ? FoodOrder.fromDoc(d) : null);

  Stream<List<OrderItem>> watchOrderItems(String orderId) => _orders
      .doc(orderId)
      .collection('items')
      .snapshots()
      .map((s) => s.docs.map(OrderItem.fromDoc).toList());

  Stream<List<FoodOrder>> watchTableOrders(String tableId) =>
      _orders.where('tableId', isEqualTo: tableId).snapshots().map((s) {
        final orders = s.docs.map(FoodOrder.fromDoc).toList();
        orders.sort(
          (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
            a.createdAt ?? DateTime(0),
          ),
        );
        return orders;
      });

  Stream<List<FoodOrder>> watchKitchenOrders() => _orders
      .where(
        'status',
        whereIn: [
          OrderStatus.reviewing.name,
          OrderStatus.confirmed.name,
          OrderStatus.ready.name,
        ],
      )
      .snapshots()
      .map((s) {
        final orders = s.docs.map(FoodOrder.fromDoc).toList();
        orders.sort(
          (a, b) => (a.createdAt ?? DateTime(0)).compareTo(
            b.createdAt ?? DateTime(0),
          ),
        );
        return orders;
      });

  Stream<List<FoodOrder>> watchTakeawayOrders() => _orders
      .where('source', isEqualTo: OrderSource.takeaway.name)
      .snapshots()
      .map((s) {
        final orders = s.docs.map(FoodOrder.fromDoc).toList();
        orders.sort(
          (a, b) => (b.createdAt ?? DateTime(0)).compareTo(
            a.createdAt ?? DateTime(0),
          ),
        );
        return orders;
      });

  Stream<List<FoodOrder>> watchCustomerOrders({
    required String customerUid,
    required String qrToken,
  }) => _orders.where('customerUid', isEqualTo: customerUid).snapshots().map((
    s,
  ) {
    final orders = s.docs
        .map(FoodOrder.fromDoc)
        .where((order) => order.qrToken == qrToken)
        .toList();
    orders.sort(
      (a, b) =>
          (b.createdAt ?? DateTime(0)).compareTo(a.createdAt ?? DateTime(0)),
    );
    return orders;
  });

  Future<User> ensureAnonymousCustomer() async {
    if (kIsWeb) {
      await auth.setPersistence(Persistence.SESSION);
    }

    final current = auth.currentUser;

    if (current != null) {
      if (!current.isAnonymous) {
        throw StateError(
          'Customer QR ordering requires an anonymous Firebase session.',
        );
      }

      return current;
    }

    final credential = await auth.signInAnonymously();
    final user = credential.user;

    if (user == null || !user.isAnonymous) {
      throw StateError('Could not establish an anonymous customer session.');
    }

    return user;
  }

  Future<List<String>> submitCustomerOrder({
    required String qrToken,
    required List<CartLine> lines,
  }) async {
    if (lines.isEmpty) throw StateError('The cart is empty.');

    final session = await qrRepository.requireActiveSession(qrToken);
    final user = await ensureAnonymousCustomer();

    final hasDineIn = lines.any((line) => !line.takeaway);
    final hasTakeaway = lines.any((line) => line.takeaway);
    final dineInOrderRef = hasDineIn ? _orders.doc() : null;
    final takeawayOrderRef = hasTakeaway ? _orders.doc() : null;
    final takeawayNumber = hasTakeaway
        ? DateTime.now().millisecondsSinceEpoch.remainder(100000)
        : null;

    await db.runTransaction((tx) async {
      // All reads must happen before writes in a Firestore transaction.
      final sessionDoc = await tx.get(db.collection('qrSessions').doc(qrToken));
      if (!sessionDoc.exists ||
          !(sessionDoc.data()?['active'] as bool? ?? false)) {
        throw StateError('This QR session is no longer active.');
      }

      final validated =
          <
            ({
              MenuItem item,
              CartLine line,
              int unitPrice,
              List<MenuModifier> modifiers,
              List<MenuOption> options,
            })
          >[];

      for (final line in lines) {
        if (line.quantity < 1 ||
            line.quantity > AppConstants.maxCustomerQuantity) {
          throw StateError(
            'Quantity must be between 1 and ${AppConstants.maxCustomerQuantity}.',
          );
        }

        final menuDoc = await tx.get(_menu.doc(line.item.id));
        if (!menuDoc.exists) {
          throw StateError('${line.item.name} no longer exists.');
        }

        final current = MenuItem.fromDoc(menuDoc);
        if (!current.available) {
          throw StateError('${current.name} is currently unavailable.');
        }

        if (line.modifiers.length > 1) {
          throw StateError('Choose only one modifier for ${current.name}.');
        }

        final currentModifiers = <MenuModifier>[];
        for (final selected in line.modifiers) {
          final matching = current.modifiers
              .where((modifier) => modifier.id == selected.id)
              .toList();
          if (matching.isEmpty) {
            throw StateError(
              'A selected modifier for ${current.name} is no longer supported.',
            );
          }
          currentModifiers.add(matching.single);
        }

        final currentOptions = <MenuOption>[];
        for (final selected in line.options) {
          final matching = current.options
              .where((option) => option.id == selected.id)
              .toList();
          if (matching.isEmpty) {
            throw StateError(
              'A selected option for ${current.name} is no longer supported.',
            );
          }
          currentOptions.add(matching.single);
        }

        final modifierDelta = currentModifiers.fold<int>(
          0,
          (sum, modifier) => sum + modifier.priceDeltaCents,
        );
        final optionDelta = currentOptions.fold<int>(
          0,
          (sum, option) => sum + option.priceDeltaCents,
        );

        validated.add((
          item: current,
          line: line,
          unitPrice: current.priceCents + modifierDelta + optionDelta,
          modifiers: currentModifiers,
          options: currentOptions,
        ));
      }

      if (dineInOrderRef != null) {
        tx.set(dineInOrderRef, {
          'source': OrderSource.customer.name,
          'status': OrderStatus.reviewing.name,
          'tableId': session.tableId,
          'tableNumber': session.tableNumber,
          'qrToken': qrToken,
          'customerUid': user.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });

        for (final entry in validated.where((entry) => !entry.line.takeaway)) {
          tx.set(dineInOrderRef.collection('items').doc(), {
            'menuItemId': entry.item.id,
            'name': entry.item.name,
            'unitPriceCents': entry.unitPrice,
            'quantity': entry.line.quantity,
            'notes': entry.line.notes.trim(),
            'modifiers': entry.modifiers.map((m) => m.toMap()).toList(),
            'options': entry.options.map((o) => o.toMap()).toList(),
            'served': false,
            'servedAt': null,
          });
        }

        tx.update(db.collection('tables').doc(session.tableId), {
          'status': TableStatus.occupied.name,
          'updatedAt': FieldValue.serverTimestamp(),
        });
      }

      if (takeawayOrderRef != null) {
        tx.set(takeawayOrderRef, {
          'source': OrderSource.takeaway.name,
          'status': OrderStatus.reviewing.name,
          'originTableId': session.tableId,
          'originTableNumber': session.tableNumber,
          'takeawayNumber': takeawayNumber,
          'qrToken': qrToken,
          'customerUid': user.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });

        for (final entry in validated.where((entry) => entry.line.takeaway)) {
          tx.set(takeawayOrderRef.collection('items').doc(), {
            'menuItemId': entry.item.id,
            'name': entry.item.name,
            'unitPriceCents': entry.unitPrice,
            'quantity': entry.line.quantity,
            'notes': entry.line.notes.trim(),
            'modifiers': entry.modifiers.map((m) => m.toMap()).toList(),
            'options': entry.options.map((o) => o.toMap()).toList(),
            'served': false,
            'servedAt': null,
          });
        }
      }
    });

    return [
      if (dineInOrderRef != null) dineInOrderRef.id,
      if (takeawayOrderRef != null) takeawayOrderRef.id,
    ];
  }

  Future<String> createStaffDineInOrder({
    required RestaurantTable table,
    required StaffMember staff,
    required List<CartLine> lines,
  }) async {
    if (lines.isEmpty) throw StateError('Select at least one menu item.');
    if (!table.serviceEnabled) {
      throw StateError('This table is currently unavailable.');
    }

    final token = table.activeQrSessionId;

    return _createStaffOrder(
      source: OrderSource.staff,
      tableId: table.id,
      tableNumber: table.number,
      qrToken: token != null && token.isNotEmpty ? token : null,
      staff: staff,
      lines: lines,
    );
  }

  Future<String> createTakeawayOrder({
    required StaffMember staff,
    required List<CartLine> lines,
    String customerName = '',
    String? originTableId,
    int? originTableNumber,
  }) async {
    final orderId = await _createStaffOrder(
      source: OrderSource.takeaway,
      staff: staff,
      lines: lines,
      customerName: customerName,
      originTableId: originTableId,
      originTableNumber: originTableNumber,
    );
    return orderId;
  }

  Future<String> _createStaffOrder({
    required OrderSource source,
    required StaffMember staff,
    required List<CartLine> lines,
    String? tableId,
    int? tableNumber,
    String? originTableId,
    int? originTableNumber,
    String? qrToken,
    String customerName = '',
  }) async {
    if (lines.isEmpty) throw StateError('Select at least one menu item.');
    final orderRef = _orders.doc();
    final validated =
        <
          ({
            MenuItem item,
            CartLine line,
            int unitPrice,
            List<MenuModifier> modifiers,
            List<MenuOption> options,
          })
        >[];

    for (final line in lines) {
      if (line.quantity < 1 ||
          line.quantity > AppConstants.maxCustomerQuantity) {
        throw StateError(
          'Quantity must be between 1 and ${AppConstants.maxCustomerQuantity}.',
        );
      }
      final menuDoc = await _menu.doc(line.item.id).get();
      if (!menuDoc.exists) {
        throw StateError('${line.item.name} no longer exists.');
      }
      final current = MenuItem.fromDoc(menuDoc);
      if (!current.available) {
        throw StateError('${current.name} is unavailable.');
      }
      if (line.modifiers.length > 1) {
        throw StateError('Choose only one modifier for ${current.name}.');
      }

      final modifiers = <MenuModifier>[];
      for (final chosen in line.modifiers) {
        final matches = current.modifiers
            .where((m) => m.id == chosen.id)
            .toList();
        if (matches.isEmpty) {
          throw StateError('Unsupported modifier on ${current.name}.');
        }
        modifiers.add(matches.single);
      }

      final options = <MenuOption>[];
      for (final chosen in line.options) {
        final matches = current.options
            .where((o) => o.id == chosen.id)
            .toList();
        if (matches.isEmpty) {
          throw StateError('Unsupported option on ${current.name}.');
        }
        options.add(matches.single);
      }

      final unitPrice =
          current.priceCents +
          modifiers.fold<int>(0, (sum, m) => sum + m.priceDeltaCents) +
          options.fold<int>(0, (sum, o) => sum + o.priceDeltaCents);

      validated.add((
        item: current,
        line: line,
        unitPrice: unitPrice,
        modifiers: modifiers,
        options: options,
      ));
    }

    final batch = db.batch();
    final takeawayNumber = source == OrderSource.takeaway
        ? DateTime.now().millisecondsSinceEpoch.remainder(100000)
        : null;
    batch.set(orderRef, {
      'source': source.name,
      'status': OrderStatus.confirmed.name,
      'tableId': tableId,
      'tableNumber': tableNumber,
      'originTableId': ?originTableId,
      'originTableNumber': ?originTableNumber,
      'qrToken': qrToken,
      'customerName': customerName.trim().isEmpty ? null : customerName.trim(),
      'staffId': staff.id,
      'staffName': staff.name,
      'takeawayNumber': takeawayNumber,
      'createdAt': FieldValue.serverTimestamp(),
      'confirmedAt': FieldValue.serverTimestamp(),
    });
    for (final entry in validated) {
      batch.set(orderRef.collection('items').doc(), {
        'menuItemId': entry.item.id,
        'name': entry.item.name,
        'unitPriceCents': entry.unitPrice,
        'quantity': entry.line.quantity,
        'notes': entry.line.notes.trim(),
        'modifiers': entry.modifiers.map((m) => m.toMap()).toList(),
        'options': entry.options.map((o) => o.toMap()).toList(),
        'served': false,
        'servedAt': null,
      });
    }

    if (source == OrderSource.staff && tableId != null && tableId.isNotEmpty) {
      batch.update(db.collection('tables').doc(tableId), {
        'status': TableStatus.occupied.name,
        'updatedAt': FieldValue.serverTimestamp(),
      });
    }
    await batch.commit();
    return orderRef.id;
  }

  Future<void> editCustomerItem({
    required String orderId,
    required String itemId,
    required int quantity,
    required String notes,
  }) async {
    if (quantity < 1 || quantity > AppConstants.maxCustomerQuantity) {
      throw StateError(
        'Quantity must be between 1 and ${AppConstants.maxCustomerQuantity}.',
      );
    }
    final user = await ensureAnonymousCustomer();
    final orderRef = _orders.doc(orderId);
    final itemRef = orderRef.collection('items').doc(itemId);
    await db.runTransaction((tx) async {
      final orderDoc = await tx.get(orderRef);
      final order = _ownedReview(orderDoc, user.uid);
      if (!order.isReviewOpen()) {
        throw StateError('The five-minute review window has ended.');
      }
      final itemDoc = await tx.get(itemRef);
      if (!itemDoc.exists) throw StateError('Order item not found.');

      final data = itemDoc.data() ?? const <String, dynamic>{};
      final nextNotes = notes.trim();
      final currentQuantity = (data['quantity'] as num?)?.round() ?? 0;
      final currentNotes = (data['notes'] as String? ?? '').trim();
      if (currentQuantity == quantity && currentNotes == nextNotes) {
        return;
      }

      tx.update(itemRef, {'quantity': quantity, 'notes': nextNotes});
    });
  }

  Future<void> cancelCustomerOrder(String orderId) async {
    final user = await ensureAnonymousCustomer();
    final ref = _orders.doc(orderId);
    await db.runTransaction((tx) async {
      final doc = await tx.get(ref);
      final order = _ownedReview(doc, user.uid);
      if (!order.isReviewOpen()) {
        throw StateError('The five-minute review window has ended.');
      }
      tx.update(ref, {
        'status': OrderStatus.voided.name,
        'voidedAt': FieldValue.serverTimestamp(),
        'voidReason': 'customer_cancelled_during_review',
      });
    });
  }

  Future<void> confirmCustomerOrder(String orderId) async {
    final user = await ensureAnonymousCustomer();
    final ref = _orders.doc(orderId);
    await db.runTransaction((tx) async {
      final doc = await tx.get(ref);
      final order = _ownedReview(doc, user.uid);
      if (!order.isReviewOpen()) {
        throw StateError('The review window has already ended.');
      }
      tx.update(ref, {
        'status': OrderStatus.confirmed.name,
        'confirmedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  FoodOrder _ownedReview(
    DocumentSnapshot<Map<String, dynamic>> doc,
    String uid,
  ) {
    if (!doc.exists) throw StateError('Order not found.');
    final order = FoodOrder.fromDoc(doc);
    if (order.customerUid != uid) {
      throw StateError(
        'This order does not belong to the current customer session.',
      );
    }
    if (order.status != OrderStatus.reviewing) {
      throw StateError('This order is no longer under review.');
    }
    return order;
  }

  Future<void> markReady(String orderId) async {
    final ref = _orders.doc(orderId);
    await db.runTransaction((tx) async {
      final doc = await tx.get(ref);
      if (!doc.exists) throw StateError('Order not found.');
      final order = FoodOrder.fromDoc(doc);
      if (order.status == OrderStatus.reviewing && order.isReviewOpen()) {
        throw StateError('Customer review is still active.');
      }
      if (order.status != OrderStatus.confirmed &&
          order.status != OrderStatus.reviewing) {
        throw StateError('Only preparing orders can be marked ready.');
      }
      tx.update(ref, {
        'status': OrderStatus.ready.name,
        'readyAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<void> markItemServed(String orderId, String itemId) async {
    final orderRef = _orders.doc(orderId);
    final itemRef = orderRef.collection('items').doc(itemId);
    final orderDoc = await orderRef.get();
    if (!orderDoc.exists) throw StateError('Order not found.');
    final order = FoodOrder.fromDoc(orderDoc);
    if ([
      OrderStatus.paid,
      OrderStatus.voided,
      OrderStatus.served,
    ].contains(order.status)) {
      throw StateError('This order can no longer be served.');
    }
    if (order.status == OrderStatus.reviewing && order.isReviewOpen()) {
      throw StateError('Customer review is still active.');
    }
    final itemDoc = await itemRef.get();
    if (!itemDoc.exists) throw StateError('Order item not found.');
    if (itemDoc.data()?['served'] == true) return;
    await itemRef.update({
      'served': true,
      'servedAt': FieldValue.serverTimestamp(),
    });

    final allItems = await orderRef.collection('items').get();
    if (allItems.docs.isNotEmpty &&
        allItems.docs.every((d) => d.data()['served'] == true)) {
      await orderRef.update({
        'status': OrderStatus.served.name,
        'servedAt': FieldValue.serverTimestamp(),
      });
    }
  }

  Future<void> markWholeOrderServed(String orderId) async {
    final orderRef = _orders.doc(orderId);
    final orderDoc = await orderRef.get();
    if (!orderDoc.exists) throw StateError('Order not found.');
    final order = FoodOrder.fromDoc(orderDoc);
    if (order.status != OrderStatus.ready ||
        order.source == OrderSource.takeaway) {
      throw StateError('Only ready dine-in orders can be served together.');
    }
    final items = await orderRef.collection('items').get();
    final batch = db.batch();
    for (final item in items.docs) {
      batch.update(item.reference, {
        'served': true,
        'servedAt': FieldValue.serverTimestamp(),
      });
    }
    batch.update(orderRef, {
      'status': OrderStatus.served.name,
      'servedAt': FieldValue.serverTimestamp(),
    });
    await batch.commit();
  }

  Future<void> collectTakeaway(String orderId) async {
    final ref = _orders.doc(orderId);
    await db.runTransaction((tx) async {
      final doc = await tx.get(ref);
      if (!doc.exists) throw StateError('Order not found.');
      final order = FoodOrder.fromDoc(doc);
      if (order.source != OrderSource.takeaway ||
          order.status != OrderStatus.ready) {
        throw StateError('Only a ready takeaway order can be collected.');
      }
      tx.update(ref, {
        'status': OrderStatus.served.name,
        'servedAt': FieldValue.serverTimestamp(),
        'collectedAt': FieldValue.serverTimestamp(),
      });
    });
  }

  Future<int> orderSubtotalCents(String orderId) async {
    final items = await _orders.doc(orderId).collection('items').get();
    return items.docs.fold<int>(0, (sum, doc) {
      final item = OrderItem.fromDoc(doc);
      return sum + item.lineTotalCents;
    });
  }
}
