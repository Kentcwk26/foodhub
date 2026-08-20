import 'package:cloud_firestore/cloud_firestore.dart';

DateTime? _date(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

Map<String, dynamic> _map(Map<String, dynamic>? value) => value ?? const {};

enum StaffRole { manager, cashier, waiter, kitchen }

enum TableStatus { available, occupied, paymentPending }

enum OrderSource { customer, staff, takeaway }

enum OrderStatus { reviewing, confirmed, ready, served, paid, voided }

enum ReservationStatus { booked, delayed, seated, completed, cancelled, noShow }

enum PaymentMethod { cash, card }

enum PayrollStatus { draft, paid }

String enumName(Enum value) => value.name;

T enumByName<T extends Enum>(List<T> values, dynamic raw, T fallback) {
  final name = raw?.toString();
  return values.firstWhere((e) => e.name == name, orElse: () => fallback);
}

class StaffMember {
  const StaffMember({
    required this.id,
    required this.name,
    required this.pin,
    required this.role,
    required this.active,
    required this.hourlyRateCents,
  });
  final String id;
  final String name;
  final String pin;
  final StaffRole role;
  final bool active;
  final int hourlyRateCents;

  factory StaffMember.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return StaffMember(
      id: doc.id,
      name: d['name'] as String? ?? '',
      pin: d['pin'] as String? ?? '',
      role: enumByName(StaffRole.values, d['role'], StaffRole.waiter),
      active: d['active'] as bool? ?? true,
      hourlyRateCents: (d['hourlyRateCents'] as num?)?.round() ?? 0,
    );
  }

  Map<String, dynamic> toMap() => {
    'name': name,
    'pin': pin,
    'role': role.name,
    'active': active,
    'hourlyRateCents': hourlyRateCents,
  };
}

class RestaurantTable {
  const RestaurantTable({
    required this.id,
    required this.number,
    required this.capacity,
    required this.status,
    this.activeQrSessionId,
    this.serviceEnabled = true,
  });
  final String id;
  final int number;
  final int capacity;
  final TableStatus status;
  final String? activeQrSessionId;
  final bool serviceEnabled;

  bool get qrActive =>
      activeQrSessionId != null && activeQrSessionId!.isNotEmpty;

  factory RestaurantTable.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return RestaurantTable(
      id: doc.id,
      number: (d['number'] as num?)?.round() ?? 0,
      capacity: (d['capacity'] as num?)?.round() ?? 0,
      status: enumByName(
        TableStatus.values,
        d['status'],
        TableStatus.available,
      ),
      activeQrSessionId: d['activeQrSessionId'] as String?,
      serviceEnabled: d['serviceEnabled'] as bool? ?? true,
    );
  }
}

class QrSession {
  const QrSession({
    required this.token,
    required this.tableId,
    required this.tableNumber,
    required this.active,
    this.createdByStaffId,
    this.createdByStaffName,
    this.createdAt,
  });
  final String token;
  final String tableId;
  final int tableNumber;
  final bool active;
  final String? createdByStaffId;
  final String? createdByStaffName;
  final DateTime? createdAt;

  factory QrSession.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return QrSession(
      token: doc.id,
      tableId: d['tableId'] as String? ?? '',
      tableNumber: (d['tableNumber'] as num?)?.round() ?? 0,
      active: d['active'] as bool? ?? false,
      createdByStaffId: d['createdByStaffId'] as String?,
      createdByStaffName: d['createdByStaffName'] as String?,
      createdAt: _date(d['createdAt']),
    );
  }
}

class MenuCategory {
  const MenuCategory({
    required this.id,
    required this.name,
    this.code = '',
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String name;
  final String code;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  factory MenuCategory.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return MenuCategory(
      id: doc.id,
      name: d['name'] as String? ?? '',
      code: d['code'] as String? ?? '',
      createdAt: _date(d['createdAt']),
      updatedAt: _date(d['updatedAt']),
    );
  }
}

class MenuModifier {
  const MenuModifier({
    required this.id,
    required this.name,
    required this.priceDeltaCents,
  });
  final String id;
  final String name;
  final int priceDeltaCents;

  factory MenuModifier.fromMap(Map<String, dynamic> d) => MenuModifier(
    id: d['id'] as String? ?? '',
    name: d['name'] as String? ?? '',
    priceDeltaCents: (d['priceDeltaCents'] as num?)?.round() ?? 0,
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'priceDeltaCents': priceDeltaCents,
  };
}

class MenuOption {
  const MenuOption({
    required this.id,
    required this.name,
    required this.priceDeltaCents,
    this.group = '',
  });
  final String id;
  final String name;
  final int priceDeltaCents;

  /// Options in the same non-empty group are mutually exclusive.
  /// Different groups can still be selected together.
  ///
  /// Example:
  /// - group `Spaghetti`: Extra Spaghetti / Less Spaghetti
  /// - group `Coleslaw`: Extra Coleslaw / Less Coleslaw / No Coleslaw
  /// - group `Fries`: Extra Fries / Less Fries / No Fries
  final String group;

  factory MenuOption.fromMap(Map<String, dynamic> d) => MenuOption(
    id: d['id'] as String? ?? '',
    name: d['name'] as String? ?? '',
    priceDeltaCents: (d['priceDeltaCents'] as num?)?.round() ?? 0,
    group: d['group'] as String? ?? '',
  );

  Map<String, dynamic> toMap() => {
    'id': id,
    'name': name,
    'priceDeltaCents': priceDeltaCents,
    'group': group.trim(),
  };
}

class MenuItem {
  const MenuItem({
    required this.id,
    required this.name,
    required this.description,
    required this.priceCents,
    required this.categoryId,
    required this.available,
    this.code = '',
    this.imageUrl,
    this.imagePath,
    this.videoUrl,
    this.videoPath,
    this.modifiers = const [],
    this.options = const [],
  });
  final String id;
  final String name;
  final String description;
  final int priceCents;
  final String categoryId;
  final bool available;
  final String code;
  final String? imageUrl;
  final String? imagePath;
  final String? videoUrl;
  final String? videoPath;
  final List<MenuModifier> modifiers;
  final List<MenuOption> options;

  factory MenuItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    final modifiers = (d['modifiers'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => MenuModifier.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    final options = (d['options'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => MenuOption.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    return MenuItem(
      id: doc.id,
      name: d['name'] as String? ?? '',
      description: d['description'] as String? ?? '',
      priceCents: (d['priceCents'] as num?)?.round() ?? 0,
      categoryId: d['categoryId'] as String? ?? '',
      available: d['available'] as bool? ?? true,
      code: d['code'] as String? ?? '',
      imageUrl: d['imageUrl'] as String?,
      imagePath: d['imagePath'] as String?,
      videoUrl: d['videoUrl'] as String?,
      videoPath: d['videoPath'] as String?,
      modifiers: modifiers,
      options: options,
    );
  }
}

class OrderItem {
  const OrderItem({
    required this.id,
    required this.menuItemId,
    required this.name,
    required this.unitPriceCents,
    required this.quantity,
    this.notes = '',
    this.served = false,
    this.servedAt,
    this.modifiers = const [],
    this.options = const [],
  });
  final String id;
  final String menuItemId;
  final String name;
  final int unitPriceCents;
  final int quantity;
  final String notes;
  final bool served;
  final DateTime? servedAt;
  final List<MenuModifier> modifiers;
  final List<MenuOption> options;

  int get lineTotalCents => unitPriceCents * quantity;

  factory OrderItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    final modifiers = (d['modifiers'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => MenuModifier.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    final options = (d['options'] as List? ?? const [])
        .whereType<Map>()
        .map((m) => MenuOption.fromMap(Map<String, dynamic>.from(m)))
        .toList();
    return OrderItem(
      id: doc.id,
      menuItemId: d['menuItemId'] as String? ?? '',
      name: d['name'] as String? ?? '',
      unitPriceCents: (d['unitPriceCents'] as num?)?.round() ?? 0,
      quantity: (d['quantity'] as num?)?.round() ?? 0,
      notes: d['notes'] as String? ?? '',
      served: d['served'] as bool? ?? false,
      servedAt: _date(d['servedAt']),
      modifiers: modifiers,
      options: options,
    );
  }
}

class FoodOrder {
  const FoodOrder({
    required this.id,
    required this.source,
    required this.status,
    this.tableId,
    this.tableNumber,
    this.originTableId,
    this.originTableNumber,
    this.qrToken,
    this.customerUid,
    this.customerName,
    this.staffId,
    this.staffName,
    this.takeawayNumber,
    this.createdAt,
    this.confirmedAt,
  });
  final String id;
  final OrderSource source;
  final OrderStatus status;
  final String? tableId;
  final int? tableNumber;

  final String? originTableId;
  final int? originTableNumber;

  final String? qrToken;
  final String? customerUid;
  final String? customerName;
  final String? staffId;
  final String? staffName;
  final int? takeawayNumber;
  final DateTime? createdAt;
  final DateTime? confirmedAt;

  DateTime? get reviewEndsAt => createdAt?.add(const Duration(minutes: 5));

  bool isReviewOpen([DateTime? now]) {
    if (status != OrderStatus.reviewing || createdAt == null) return false;
    return (now ?? DateTime.now()).isBefore(reviewEndsAt!);
  }

  OrderStatus effectiveStatus([DateTime? now]) {
    if (status == OrderStatus.reviewing && !isReviewOpen(now)) {
      return OrderStatus.confirmed;
    }
    return status;
  }

  factory FoodOrder.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return FoodOrder(
      id: doc.id,
      source: enumByName(OrderSource.values, d['source'], OrderSource.staff),
      status: enumByName(
        OrderStatus.values,
        d['status'],
        OrderStatus.confirmed,
      ),
      tableId: d['tableId'] as String?,
      tableNumber: (d['tableNumber'] as num?)?.round(),
      originTableId: d['originTableId'] as String?,
      originTableNumber: (d['originTableNumber'] as num?)?.round(),
      qrToken: d['qrToken'] as String?,
      customerUid: d['customerUid'] as String?,
      customerName: d['customerName'] as String?,
      staffId: d['staffId'] as String?,
      staffName: d['staffName'] as String?,
      takeawayNumber: (d['takeawayNumber'] as num?)?.round(),
      createdAt: _date(d['createdAt']),
      confirmedAt: _date(d['confirmedAt']),
    );
  }
}

class CartLine {
  const CartLine({
    required this.item,
    required this.quantity,
    this.notes = '',
    this.modifiers = const [],
    this.options = const [],
    this.takeaway = false,
  });
  final MenuItem item;
  final int quantity;
  final String notes;
  final List<MenuModifier> modifiers;
  final List<MenuOption> options;
  final bool takeaway;

  int get modifierDeltaCents =>
      modifiers.fold(0, (sum, m) => sum + m.priceDeltaCents);
  int get optionDeltaCents =>
      options.fold(0, (sum, o) => sum + o.priceDeltaCents);
  int get effectiveUnitCents =>
      item.priceCents + modifierDeltaCents + optionDeltaCents;
  int get lineTotalCents => effectiveUnitCents * quantity;

  CartLine copyWith({
    int? quantity,
    String? notes,
    List<MenuModifier>? modifiers,
    List<MenuOption>? options,
    bool? takeaway,
  }) => CartLine(
    item: item,
    quantity: quantity ?? this.quantity,
    notes: notes ?? this.notes,
    modifiers: modifiers ?? this.modifiers,
    options: options ?? this.options,
    takeaway: takeaway ?? this.takeaway,
  );
}

class Reservation {
  const Reservation({
    required this.id,
    required this.customerName,
    required this.phone,
    required this.guestCount,
    required this.dateTime,
    required this.status,
    this.tableId,
    this.tableNumber,
    this.notes = '',
    this.delayMinutes = 0,
  });
  final String id;
  final String customerName;
  final String phone;
  final int guestCount;

  /// Original reservation time. Delays are stored separately so staff can
  /// never extend a reservation by more than one hour in total.
  final DateTime dateTime;
  final ReservationStatus status;
  final String? tableId;
  final int? tableNumber;
  final String notes;
  final int delayMinutes;

  DateTime get effectiveDateTime =>
      dateTime.add(Duration(minutes: delayMinutes));

  factory Reservation.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return Reservation(
      id: doc.id,
      customerName: d['customerName'] as String? ?? '',
      phone: d['phone'] as String? ?? '',
      guestCount: (d['guestCount'] as num?)?.round() ?? 1,
      dateTime: _date(d['dateTime']) ?? DateTime.now(),
      status: enumByName(
        ReservationStatus.values,
        d['status'],
        ReservationStatus.booked,
      ),
      tableId: d['tableId'] as String?,
      tableNumber: (d['tableNumber'] as num?)?.round(),
      notes: d['notes'] as String? ?? '',
      delayMinutes: (d['delayMinutes'] as num?)?.round() ?? 0,
    );
  }
}

class InventoryItem {
  const InventoryItem({
    required this.id,
    required this.name,
    required this.unit,
    required this.quantity,
    required this.lowStockThreshold,
    required this.costPerUnitCents,
  });
  final String id;
  final String name;
  final String unit;
  final double quantity;
  final double lowStockThreshold;
  final int costPerUnitCents;
  bool get isLowStock => quantity <= lowStockThreshold;
  int get stockValueCents => (quantity * costPerUnitCents).round();

  factory InventoryItem.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return InventoryItem(
      id: doc.id,
      name: d['name'] as String? ?? '',
      unit: d['unit'] as String? ?? '',
      quantity: (d['quantity'] as num?)?.toDouble() ?? 0,
      lowStockThreshold: (d['lowStockThreshold'] as num?)?.toDouble() ?? 0,
      costPerUnitCents: (d['costPerUnitCents'] as num?)?.round() ?? 0,
    );
  }
}

class CashDrawerSession {
  const CashDrawerSession({
    required this.id,
    required this.openingFloatCents,
    required this.openedByStaffId,
    required this.openedByStaffName,
    required this.openedAt,
    this.closedAt,
    this.expectedCashCents,
    this.countedCashCents,
    this.differenceCents,
  });
  final String id;
  final int openingFloatCents;
  final String openedByStaffId;
  final String openedByStaffName;
  final DateTime openedAt;
  final DateTime? closedAt;
  final int? expectedCashCents;
  final int? countedCashCents;
  final int? differenceCents;
  bool get isOpen => closedAt == null;

  factory CashDrawerSession.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = _map(doc.data());
    return CashDrawerSession(
      id: doc.id,
      openingFloatCents: (d['openingFloatCents'] as num?)?.round() ?? 0,
      openedByStaffId: d['openedByStaffId'] as String? ?? '',
      openedByStaffName: d['openedByStaffName'] as String? ?? '',
      openedAt: _date(d['openedAt']) ?? DateTime.now(),
      closedAt: _date(d['closedAt']),
      expectedCashCents: (d['expectedCashCents'] as num?)?.round(),
      countedCashCents: (d['countedCashCents'] as num?)?.round(),
      differenceCents: (d['differenceCents'] as num?)?.round(),
    );
  }
}

class BillingSnapshot {
  const BillingSnapshot({
    required this.subtotalCents,
    required this.discountPercent,
    required this.discountCents,
    required this.serviceChargeCents,
    required this.serviceTaxCents,
    required this.takeawayChargeCents,
    required this.roundingCents,
    required this.grandTotalCents,
    this.discountReason,
  });
  final int subtotalCents;
  final int discountPercent;
  final int discountCents;
  final int serviceChargeCents;
  final int serviceTaxCents;
  final int takeawayChargeCents;
  final int roundingCents;
  final int grandTotalCents;
  final String? discountReason;

  Map<String, dynamic> toMap() => {
    'subtotalCents': subtotalCents,
    'discountPercent': discountPercent,
    'discountCents': discountCents,
    'serviceChargeCents': serviceChargeCents,
    'serviceTaxCents': serviceTaxCents,
    'takeawayChargeCents': takeawayChargeCents,
    'roundingCents': roundingCents,
    'grandTotalCents': grandTotalCents,
    'discountReason': discountReason,
  };
}

class TransactionRecord {
  const TransactionRecord({
    required this.id,
    required this.orderIds,
    required this.orderType,
    required this.paymentMethod,
    required this.billing,
    required this.staffId,
    required this.staffName,
    required this.createdAt,
    this.cashReceivedCents,
    this.changeCents,
    this.cashDrawerSessionId,
  });
  final String id;
  final List<String> orderIds;
  final String orderType;
  final PaymentMethod paymentMethod;
  final BillingSnapshot billing;
  final String staffId;
  final String staffName;
  final DateTime createdAt;
  final int? cashReceivedCents;
  final int? changeCents;
  final String? cashDrawerSessionId;

  factory TransactionRecord.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = _map(doc.data());
    final b = Map<String, dynamic>.from(d['billing'] as Map? ?? const {});
    return TransactionRecord(
      id: doc.id,
      orderIds: List<String>.from(d['orderIds'] as List? ?? const []),
      orderType: d['orderType'] as String? ?? '',
      paymentMethod: enumByName(
        PaymentMethod.values,
        d['paymentMethod'],
        PaymentMethod.card,
      ),
      billing: BillingSnapshot(
        subtotalCents: (b['subtotalCents'] as num?)?.round() ?? 0,
        discountPercent: (b['discountPercent'] as num?)?.round() ?? 0,
        discountCents: (b['discountCents'] as num?)?.round() ?? 0,
        serviceChargeCents: (b['serviceChargeCents'] as num?)?.round() ?? 0,
        serviceTaxCents: (b['serviceTaxCents'] as num?)?.round() ?? 0,
        takeawayChargeCents: (b['takeawayChargeCents'] as num?)?.round() ?? 0,
        roundingCents: (b['roundingCents'] as num?)?.round() ?? 0,
        grandTotalCents: (b['grandTotalCents'] as num?)?.round() ?? 0,
        discountReason: b['discountReason'] as String?,
      ),
      staffId: d['staffId'] as String? ?? '',
      staffName: d['staffName'] as String? ?? '',
      createdAt: _date(d['createdAt']) ?? DateTime.now(),
      cashReceivedCents: (d['cashReceivedCents'] as num?)?.round(),
      changeCents: (d['changeCents'] as num?)?.round(),
      cashDrawerSessionId: d['cashDrawerSessionId'] as String?,
    );
  }
}

class CustomerRecord {
  const CustomerRecord({
    required this.id,
    required this.name,
    this.phone = '',
    this.email = '',
    this.notes = '',
  });
  final String id;
  final String name;
  final String phone;
  final String email;
  final String notes;
  factory CustomerRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return CustomerRecord(
      id: doc.id,
      name: d['name'] as String? ?? '',
      phone: d['phone'] as String? ?? '',
      email: d['email'] as String? ?? '',
      notes: d['notes'] as String? ?? '',
    );
  }
}

class PayrollRecord {
  const PayrollRecord({
    required this.id,
    required this.staffId,
    required this.staffName,
    required this.periodStart,
    required this.periodEnd,
    required this.hoursWorked,
    required this.hourlyRateCents,
    required this.grossPayCents,
    required this.status,
    this.paidAt,
  });
  final String id;
  final String staffId;
  final String staffName;
  final DateTime periodStart;
  final DateTime periodEnd;
  final double hoursWorked;
  final int hourlyRateCents;
  final int grossPayCents;
  final PayrollStatus status;
  final DateTime? paidAt;
  factory PayrollRecord.fromDoc(DocumentSnapshot<Map<String, dynamic>> doc) {
    final d = _map(doc.data());
    return PayrollRecord(
      id: doc.id,
      staffId: d['staffId'] as String? ?? '',
      staffName: d['staffName'] as String? ?? '',
      periodStart: _date(d['periodStart']) ?? DateTime.now(),
      periodEnd: _date(d['periodEnd']) ?? DateTime.now(),
      hoursWorked: (d['hoursWorked'] as num?)?.toDouble() ?? 0,
      hourlyRateCents: (d['hourlyRateCents'] as num?)?.round() ?? 0,
      grossPayCents: (d['grossPayCents'] as num?)?.round() ?? 0,
      status: enumByName(
        PayrollStatus.values,
        d['status'],
        PayrollStatus.draft,
      ),
      paidAt: _date(d['paidAt']),
    );
  }
}

class RestaurantSettings {
  const RestaurantSettings({
    this.restaurantName = 'FoodHub',
    this.phone = '',
    this.address = '',
    this.receiptFooter = 'Thank you for dining with us.',
    this.serviceChargeEnabled = false,
    this.serviceChargePercent = 0,
    this.serviceChargeDineIn = true,
    this.serviceChargeTakeaway = false,
    this.serviceTaxEnabled = false,
    this.serviceTaxPercent = 0,
    this.takeawayChargeEnabled = false,
    this.takeawayChargeCents = 0,
    this.roundingEnabled = true,
    this.roundingIncrementCents = 5,
    this.discountReasonThresholdPercent = 50,
    this.closingTimeMinutes = 1439,
  });

  final String restaurantName;
  final String phone;
  final String address;
  final String receiptFooter;
  final bool serviceChargeEnabled;
  final double serviceChargePercent;
  final bool serviceChargeDineIn;
  final bool serviceChargeTakeaway;
  final bool serviceTaxEnabled;
  final double serviceTaxPercent;
  final bool takeawayChargeEnabled;
  final int takeawayChargeCents;
  final bool roundingEnabled;
  final int roundingIncrementCents;
  final int discountReasonThresholdPercent;

  /// Restaurant closing time as minutes after midnight.
  /// Defaults to 23:59 until staff configures the actual closing time.
  final int closingTimeMinutes;

  factory RestaurantSettings.fromDoc(
    DocumentSnapshot<Map<String, dynamic>> doc,
  ) {
    final d = _map(doc.data());
    return RestaurantSettings(
      restaurantName: d['restaurantName'] as String? ?? 'FoodHub',
      phone: d['phone'] as String? ?? '',
      address: d['address'] as String? ?? '',
      receiptFooter:
          d['receiptFooter'] as String? ?? 'Thank you for dining with us.',
      serviceChargeEnabled: d['serviceChargeEnabled'] as bool? ?? false,
      serviceChargePercent:
          (d['serviceChargePercent'] as num?)?.toDouble() ?? 0,
      serviceChargeDineIn: d['serviceChargeDineIn'] as bool? ?? true,
      serviceChargeTakeaway: d['serviceChargeTakeaway'] as bool? ?? false,
      serviceTaxEnabled: d['serviceTaxEnabled'] as bool? ?? false,
      serviceTaxPercent: (d['serviceTaxPercent'] as num?)?.toDouble() ?? 0,
      takeawayChargeEnabled: d['takeawayChargeEnabled'] as bool? ?? false,
      takeawayChargeCents: (d['takeawayChargeCents'] as num?)?.round() ?? 0,
      roundingEnabled: d['roundingEnabled'] as bool? ?? true,
      roundingIncrementCents:
          (d['roundingIncrementCents'] as num?)?.round() ?? 5,
      discountReasonThresholdPercent:
          (d['discountReasonThresholdPercent'] as num?)?.round() ?? 50,
      closingTimeMinutes: (d['closingTimeMinutes'] as num?)?.round() ?? 1439,
    );
  }

  Map<String, dynamic> toMap() => {
    'restaurantName': restaurantName,
    'phone': phone,
    'address': address,
    'receiptFooter': receiptFooter,
    'serviceChargeEnabled': serviceChargeEnabled,
    'serviceChargePercent': serviceChargePercent,
    'serviceChargeDineIn': serviceChargeDineIn,
    'serviceChargeTakeaway': serviceChargeTakeaway,
    'serviceTaxEnabled': serviceTaxEnabled,
    'serviceTaxPercent': serviceTaxPercent,
    'takeawayChargeEnabled': takeawayChargeEnabled,
    'takeawayChargeCents': takeawayChargeCents,
    'roundingEnabled': roundingEnabled,
    'roundingIncrementCents': roundingIncrementCents,
    'discountReasonThresholdPercent': discountReasonThresholdPercent,
    'closingTimeMinutes': closingTimeMinutes,
  };
}
