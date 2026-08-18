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

class CartController extends Notifier<Map<String, CartLine>> {
  @override
  Map<String, CartLine> build() => const {};

  void add(MenuItem item, {List<MenuModifier> modifiers = const []}) {
    final current = state[item.id];
    final next = current == null
        ? CartLine(item: item, quantity: 1, modifiers: modifiers)
        : current.copyWith(quantity: current.quantity + 1);
    state = {...state, item.id: next};
  }

  void setQuantity(String itemId, int quantity) {
    if (quantity <= 0) {
      remove(itemId);
      return;
    }
    final current = state[itemId];
    if (current == null) return;
    state = {...state, itemId: current.copyWith(quantity: quantity)};
  }

  void setNotes(String itemId, String notes) {
    final current = state[itemId];
    if (current == null) return;
    state = {...state, itemId: current.copyWith(notes: notes)};
  }

  void setModifiers(String itemId, List<MenuModifier> modifiers) {
    final current = state[itemId];
    if (current == null) return;
    state = {...state, itemId: current.copyWith(modifiers: modifiers)};
  }

  void remove(String itemId) {
    final copy = {...state}..remove(itemId);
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
