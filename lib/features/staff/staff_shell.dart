import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../providers/providers.dart';

class StaffShell extends ConsumerStatefulWidget {
  const StaffShell({super.key, required this.child});

  final Widget child;

  static const destinations =
      <({String path, String label, IconData icon, String group})>[
        (
          path: '/tables',
          label: 'Tables',
          icon: Icons.table_restaurant_outlined,
          group: 'Service',
        ),
        (
          path: '/reservations',
          label: 'Reservations',
          icon: Icons.event_outlined,
          group: 'Service',
        ),
        (
          path: '/kitchen',
          label: 'Kitchen',
          icon: Icons.soup_kitchen_outlined,
          group: 'Service',
        ),
        (
          path: '/takeaway',
          label: 'Takeaway',
          icon: Icons.takeout_dining_outlined,
          group: 'Service',
        ),
        (
          path: '/cash-drawer',
          label: 'Cash Drawer',
          icon: Icons.point_of_sale_outlined,
          group: 'Operations',
        ),
        (
          path: '/transactions',
          label: 'Transactions',
          icon: Icons.receipt_long_outlined,
          group: 'Operations',
        ),
        (
          path: '/inventory',
          label: 'Inventory',
          icon: Icons.inventory_2_outlined,
          group: 'Operations',
        ),
        (
          path: '/menu',
          label: 'Menu',
          icon: Icons.restaurant_menu_outlined,
          group: 'Operations',
        ),
        (
          path: '/reports',
          label: 'Reports',
          icon: Icons.analytics_outlined,
          group: 'Management',
        ),
        (
          path: '/customers',
          label: 'Customers',
          icon: Icons.people_outline,
          group: 'Management',
        ),
        (
          path: '/payroll',
          label: 'Payroll',
          icon: Icons.payments_outlined,
          group: 'Management',
        ),
        (
          path: '/staff',
          label: 'Staff',
          icon: Icons.badge_outlined,
          group: 'Management',
        ),
        (
          path: '/settings',
          label: 'Settings',
          icon: Icons.settings_outlined,
          group: 'Management',
        ),
      ];

  @override
  ConsumerState<StaffShell> createState() => _StaffShellState();
}

class _StaffShellState extends ConsumerState<StaffShell> {
  final _scaffoldKey = GlobalKey<ScaffoldState>();

  @override
  Widget build(BuildContext context) {
    final staff = ref.watch(staffSessionProvider);
    final path = GoRouterState.of(context).uri.path;
    final selected = _selectedDestination(path);
    final baseTheme = Theme.of(context);

    // The routed staff pages already own their AppBars. The ShellRoute owns the
    // navigation drawer and overlays one drawer button into that AppBar area.
    // A local title spacing keeps page titles clear of the overlaid button
    // without changing customer-facing screens.
    final staffTheme = baseTheme.copyWith(
      appBarTheme: baseTheme.appBarTheme.copyWith(titleSpacing: 64),
    );

    return Scaffold(
      key: _scaffoldKey,
      drawerScrimColor: baseTheme.colorScheme.scrim.withValues(alpha: 0.38),
      drawer: _StaffDrawer(
        selectedPath: selected.path,
        staffName: staff?.name,
        staffRole: staff?.role.name,
        onNavigate: _navigate,
        onLogout: _logout,
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: Theme(data: staffTheme, child: widget.child),
          ),
          Positioned(
            top: MediaQuery.paddingOf(context).top + 4,
            left: 6,
            child: _ShellDrawerButton(
              onPressed: () => _scaffoldKey.currentState?.openDrawer(),
            ),
          ),
        ],
      ),
    );
  }

  ({String path, String label, IconData icon, String group})
  _selectedDestination(String path) {
    if (path.startsWith('/tables/')) return StaffShell.destinations.first;
    return StaffShell.destinations.firstWhere(
      (item) => path == item.path || path.startsWith('${item.path}/'),
      orElse: () => StaffShell.destinations.first,
    );
  }

  void _navigate(String path) {
    _scaffoldKey.currentState?.closeDrawer();
    if (GoRouterState.of(context).uri.path != path) {
      context.go(path);
    }
  }

  void _logout() {
    _scaffoldKey.currentState?.closeDrawer();
    ref.read(staffSessionProvider.notifier).logout();
    context.go('/login');
  }
}

class _ShellDrawerButton extends StatelessWidget {
  const _ShellDrawerButton({required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface.withValues(alpha: 0.94),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: IconButton(
        tooltip: 'Open navigation',
        onPressed: onPressed,
        icon: const DrawerButtonIcon(),
      ),
    );
  }
}

class _StaffDrawer extends StatelessWidget {
  const _StaffDrawer({
    required this.selectedPath,
    required this.staffName,
    required this.staffRole,
    required this.onNavigate,
    required this.onLogout,
  });

  final String selectedPath;
  final String? staffName;
  final String? staffRole;
  final ValueChanged<String> onNavigate;
  final VoidCallback onLogout;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final width = math.min(MediaQuery.sizeOf(context).width * 0.88, 360.0);

    return Drawer(
      width: width,
      backgroundColor: scheme.surface,
      surfaceTintColor: Colors.transparent,
      child: SafeArea(
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 18, 16),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    decoration: BoxDecoration(
                      color: scheme.primaryContainer,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Icon(
                      Icons.local_dining,
                      color: scheme.onPrimaryContainer,
                      size: 27,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'FoodHub POS',
                          style: Theme.of(context).textTheme.titleLarge,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          _staffLine,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.bodyMedium
                              ?.copyWith(color: scheme.onSurfaceVariant),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(),
            Expanded(
              child: ListView(
                padding: const EdgeInsets.fromLTRB(12, 10, 12, 16),
                children: [
                  for (final group in const [
                    'Service',
                    'Operations',
                    'Management',
                  ]) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 14, 12, 7),
                      child: Text(
                        group.toUpperCase(),
                        style: Theme.of(context).textTheme.labelMedium
                            ?.copyWith(
                              color: scheme.onSurfaceVariant,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.9,
                            ),
                      ),
                    ),
                    for (final item in StaffShell.destinations.where(
                      (destination) => destination.group == group,
                    ))
                      Padding(
                        padding: const EdgeInsets.only(bottom: 3),
                        child: ListTile(
                          selected: selectedPath == item.path,
                          selectedColor: scheme.onPrimaryContainer,
                          selectedTileColor: scheme.primaryContainer,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(15),
                          ),
                          leading: Icon(item.icon),
                          title: Text(item.label),
                          trailing: selectedPath == item.path
                              ? Icon(
                                  Icons.check_rounded,
                                  color: scheme.onPrimaryContainer,
                                )
                              : null,
                          onTap: () => onNavigate(item.path),
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const Divider(),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 16),
              child: Column(
                children: [
                  if (staffName != null)
                    ListTile(
                      contentPadding: const EdgeInsets.symmetric(horizontal: 8),
                      leading: CircleAvatar(
                        backgroundColor: scheme.secondaryContainer,
                        foregroundColor: scheme.onSecondaryContainer,
                        child: Text(
                          staffName!.isEmpty
                              ? '?'
                              : staffName!.substring(0, 1).toUpperCase(),
                        ),
                      ),
                      title: Text(
                        staffName!,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: staffRole == null ? null : Text(staffRole!),
                    ),
                  const SizedBox(height: 4),
                  SizedBox(
                    width: double.infinity,
                    child: OutlinedButton.icon(
                      onPressed: onLogout,
                      icon: const Icon(Icons.logout),
                      label: const Text('Log out'),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  String get _staffLine {
    if (staffName == null || staffName!.isEmpty) return 'Restaurant POS';
    if (staffRole == null || staffRole!.isEmpty) return staffName!;
    return '$staffName • $staffRole';
  }
}
