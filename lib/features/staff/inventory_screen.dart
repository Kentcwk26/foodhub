import 'package:flutter/material.dart';

import 'inventory_items_tab.dart';
import 'purchase_orders_screen.dart';
import 'stock_movements_screen.dart';
import 'suppliers_screen.dart';
import 'waste_screen.dart';

class InventoryScreen extends StatelessWidget {
  const InventoryScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final safeInitialTab = initialTab.clamp(0, 4);

    return DefaultTabController(
      length: 5,
      initialIndex: safeInitialTab,
      child: Scaffold(
        appBar: AppBar(title: const Text('Inventory')),
        body: Column(
          children: [
            const Material(
              child: TabBar(
                isScrollable: false,
                tabs: [
                  _InventoryTab(
                    icon: Icons.inventory_2_outlined,
                    label: 'Items',
                  ),
                  _InventoryTab(
                    icon: Icons.local_shipping_outlined,
                    label: 'Suppliers',
                  ),
                  _InventoryTab(
                    icon: Icons.shopping_cart_checkout_outlined,
                    label: 'Purchase Orders',
                  ),
                  _InventoryTab(
                    icon: Icons.swap_vert,
                    label: 'Stock Movements',
                  ),
                  _InventoryTab(icon: Icons.delete_outline, label: 'Waste'),
                ],
              ),
            ),
            const Divider(height: 1),
            const Expanded(
              child: TabBarView(
                children: [
                  InventoryItemsTab(),
                  SuppliersScreen(embedded: true),
                  PurchaseOrdersScreen(embedded: true),
                  StockMovementsScreen(embedded: true),
                  WasteScreen(embedded: true),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _InventoryTab extends StatelessWidget {
  const _InventoryTab({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) => Tab(
    height: 64,
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(icon),
        const SizedBox(height: 4),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(label, maxLines: 1, textAlign: TextAlign.center),
          ),
        ),
      ],
    ),
  );
}
