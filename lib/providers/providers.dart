import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_storage/firebase_storage.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../data/repositories/ai_service.dart';
import '../data/repositories/billing_service.dart';
import '../data/repositories/cash_transaction_repository.dart';
import '../data/repositories/menu_repository.dart';
import '../data/repositories/operations_repository.dart';
import '../data/repositories/order_repository.dart';
import '../data/repositories/staff_repository.dart';
import '../data/repositories/table_qr_repository.dart';
import '../domain/models/models.dart';

final firestoreProvider = Provider<FirebaseFirestore>(
  (ref) => FirebaseFirestore.instance,
);
final firebaseAuthProvider = Provider<FirebaseAuth>(
  (ref) => FirebaseAuth.instance,
);
final firebaseStorageProvider = Provider<FirebaseStorage>(
  (ref) => FirebaseStorage.instance,
);

final billingServiceProvider = Provider<BillingService>(
  (ref) => const BillingService(),
);
final staffRepositoryProvider = Provider<StaffRepository>(
  (ref) => StaffRepository(ref.watch(firestoreProvider)),
);
final tableQrRepositoryProvider = Provider<TableQrRepository>(
  (ref) => TableQrRepository(ref.watch(firestoreProvider)),
);
final menuRepositoryProvider = Provider<MenuRepository>(
  (ref) => MenuRepository(
    ref.watch(firestoreProvider),
    ref.watch(firebaseStorageProvider),
  ),
);
final orderRepositoryProvider = Provider<OrderRepository>(
  (ref) => OrderRepository(
    ref.watch(firestoreProvider),
    ref.watch(firebaseAuthProvider),
    ref.watch(tableQrRepositoryProvider),
  ),
);
final cashTransactionRepositoryProvider = Provider<CashTransactionRepository>(
  (ref) => CashTransactionRepository(
    ref.watch(firestoreProvider),
    ref.watch(orderRepositoryProvider),
    ref.watch(billingServiceProvider),
  ),
);
final operationsRepositoryProvider = Provider<OperationsRepository>(
  (ref) => OperationsRepository(ref.watch(firestoreProvider)),
);
final foodHubAiServiceProvider = Provider<FoodHubAiService>(
  (ref) => FoodHubAiService(ref.watch(firestoreProvider)),
);

class StaffSessionController extends Notifier<StaffMember?> {
  @override
  StaffMember? build() => null;
  void login(StaffMember staff) => state = staff;
  void logout() => state = null;
}

final staffSessionProvider =
    NotifierProvider<StaffSessionController, StaffMember?>(
      StaffSessionController.new,
    );

String cartLineKey(
  MenuItem item, {
  List<MenuModifier> modifiers = const [],
  List<MenuOption> options = const [],
  bool takeaway = false,
}) {
  final modifierIds = modifiers.map((modifier) => modifier.id).toList()..sort();
  final optionIds = options.map((option) => option.id).toList()..sort();
  final fulfilment = takeaway ? 'takeaway' : 'dineIn';

  return '${item.id}|m:${modifierIds.join(',')}|o:${optionIds.join(',')}|f:$fulfilment';
}

String cartLineKeyForLine(CartLine line) => cartLineKey(
  line.item,
  modifiers: line.modifiers,
  options: line.options,
  takeaway: line.takeaway,
);

class CartController extends Notifier<Map<String, CartLine>> {
  @override
  Map<String, CartLine> build() => const {};

  void add(
    MenuItem item, {
    List<MenuModifier> modifiers = const [],
    List<MenuOption> options = const [],
    bool takeaway = false,
  }) {
    final key = cartLineKey(
      item,
      modifiers: modifiers,
      options: options,
      takeaway: takeaway,
    );
    final current = state[key];
    final next = current == null
        ? CartLine(
            item: item,
            quantity: 1,
            modifiers: modifiers,
            options: options,
            takeaway: takeaway,
          )
        : current.copyWith(quantity: current.quantity + 1);

    state = {...state, key: next};
  }

  void setQuantity(String lineKey, int quantity) {
    if (quantity <= 0) {
      remove(lineKey);
      return;
    }

    final current = state[lineKey];
    if (current == null) return;

    state = {...state, lineKey: current.copyWith(quantity: quantity)};
  }

  void setNotes(String lineKey, String notes) {
    final current = state[lineKey];
    if (current == null) return;

    state = {...state, lineKey: current.copyWith(notes: notes)};
  }

  void setModifiers(String lineKey, List<MenuModifier> modifiers) {
    final current = state[lineKey];
    if (current == null) return;

    _replaceLine(lineKey, current.copyWith(modifiers: modifiers));
  }

  void setOptions(String lineKey, List<MenuOption> options) {
    final current = state[lineKey];
    if (current == null) return;

    _replaceLine(lineKey, current.copyWith(options: options));
  }

  void setTakeaway(String lineKey, bool takeaway) {
    final current = state[lineKey];
    if (current == null || current.takeaway == takeaway) return;

    _replaceLine(lineKey, current.copyWith(takeaway: takeaway));
  }

  void _replaceLine(String oldKey, CartLine next) {
    final nextKey = cartLineKeyForLine(next);
    final copy = {...state}..remove(oldKey);
    final existing = copy[nextKey];

    copy[nextKey] = existing == null
        ? next
        : existing.copyWith(
            quantity: existing.quantity + next.quantity,
            notes: next.notes.isNotEmpty ? next.notes : existing.notes,
          );

    state = copy;
  }

  void remove(String lineKey) {
    final copy = {...state}..remove(lineKey);
    state = copy;
  }

  void clear() => state = const {};
}

final cartProvider = NotifierProvider<CartController, Map<String, CartLine>>(
  CartController.new,
);

final tablesProvider = StreamProvider<List<RestaurantTable>>(
  (ref) => ref.watch(tableQrRepositoryProvider).watchTables(),
);
final menuCategoriesProvider = StreamProvider<List<MenuCategory>>(
  (ref) => ref.watch(menuRepositoryProvider).watchCategories(),
);
final allMenuItemsProvider = StreamProvider<List<MenuItem>>(
  (ref) => ref.watch(menuRepositoryProvider).watchAllItems(),
);
final availableMenuItemsProvider = StreamProvider<List<MenuItem>>(
  (ref) => ref.watch(menuRepositoryProvider).watchAvailableItems(),
);
final kitchenOrdersProvider = StreamProvider<List<FoodOrder>>(
  (ref) => ref.watch(orderRepositoryProvider).watchKitchenOrders(),
);
final takeawayOrdersProvider = StreamProvider<List<FoodOrder>>(
  (ref) => ref.watch(orderRepositoryProvider).watchTakeawayOrders(),
);
final openCashDrawerProvider = StreamProvider<CashDrawerSession?>(
  (ref) => ref.watch(cashTransactionRepositoryProvider).watchOpenDrawer(),
);
final transactionsProvider = StreamProvider<List<TransactionRecord>>(
  (ref) => ref.watch(cashTransactionRepositoryProvider).watchTransactions(),
);
final reservationsProvider = StreamProvider<List<Reservation>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchReservations(),
);
final inventoryProvider = StreamProvider<List<InventoryItem>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchInventory(),
);
final suppliersProvider = StreamProvider<List<Supplier>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchSuppliers(),
);
final inventoryMovementsProvider = StreamProvider<List<InventoryMovement>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchInventoryMovements(),
);
final purchaseOrdersProvider = StreamProvider<List<PurchaseOrder>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchPurchaseOrders(),
);
final expensesProvider = StreamProvider<List<ExpenseRecord>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchExpenses(),
);
final wasteRecordsProvider = StreamProvider<List<WasteRecord>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchWasteRecords(),
);
final cashDrawerSessionsProvider = StreamProvider<List<CashDrawerSession>>(
  (ref) => ref.watch(cashTransactionRepositoryProvider).watchDrawerSessions(),
);
final customersProvider = StreamProvider<List<CustomerRecord>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchCustomers(),
);
final payrollProvider = StreamProvider<List<PayrollRecord>>(
  (ref) => ref.watch(operationsRepositoryProvider).watchPayroll(),
);
final staffProvider = StreamProvider<List<StaffMember>>(
  (ref) => ref.watch(staffRepositoryProvider).watchStaff(),
);
final settingsProvider = StreamProvider<RestaurantSettings>(
  (ref) => ref.watch(operationsRepositoryProvider).watchSettings(),
);

final tableProvider = StreamProvider.family<RestaurantTable?, String>(
  (ref, id) => ref.watch(tableQrRepositoryProvider).watchTable(id),
);
final tableOrdersProvider = StreamProvider.family<List<FoodOrder>, String>(
  (ref, id) => ref.watch(orderRepositoryProvider).watchTableOrders(id),
);
final qrSessionProvider = StreamProvider.family<QrSession?, String>(
  (ref, token) => ref.watch(tableQrRepositoryProvider).watchQrSession(token),
);
final orderProvider = StreamProvider.family<FoodOrder?, String>(
  (ref, id) => ref.watch(orderRepositoryProvider).watchOrder(id),
);
final orderItemsProvider = StreamProvider.family<List<OrderItem>, String>(
  (ref, id) => ref.watch(orderRepositoryProvider).watchOrderItems(id),
);
