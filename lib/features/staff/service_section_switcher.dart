import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

enum ServiceSection { tables, reservations, takeaway }

class ServiceSectionSwitcher extends StatelessWidget {
  const ServiceSectionSwitcher({super.key, required this.selected});

  final ServiceSection selected;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: SegmentedButton<ServiceSection>(
        showSelectedIcon: false,
        segments: const [
          ButtonSegment(
            value: ServiceSection.tables,
            icon: Icon(Icons.table_restaurant_outlined),
            label: Text('Tables'),
          ),
          ButtonSegment(
            value: ServiceSection.reservations,
            icon: Icon(Icons.event_outlined),
            label: Text('Reservations'),
          ),
          ButtonSegment(
            value: ServiceSection.takeaway,
            icon: Icon(Icons.takeout_dining_outlined),
            label: Text('Takeaway'),
          ),
        ],
        selected: {selected},
        style: ButtonStyle(
          visualDensity: VisualDensity.compact,
          side: WidgetStateProperty.resolveWith(
            (states) => BorderSide(
              color: states.contains(WidgetState.selected)
                  ? scheme.primary
                  : scheme.outlineVariant,
            ),
          ),
        ),
        onSelectionChanged: (selection) {
          final next = selection.first;
          if (next == selected) return;

          final path = switch (next) {
            ServiceSection.tables => '/tables',
            ServiceSection.reservations => '/reservations',
            ServiceSection.takeaway => '/takeaway',
          };

          context.go(path);
        },
      ),
    );
  }
}
