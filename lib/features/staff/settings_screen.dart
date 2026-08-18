import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Settings')),
      body: settings.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => Center(child: Text('$e')),
        data: (value) => _SettingsForm(
          key: ValueKey(value.hashCode),
          settings: value,
          onSave: (next) async {
            try {
              await ref.read(operationsRepositoryProvider).saveSettings(next);
              if (context.mounted)
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Settings saved.')),
                );
            } catch (e) {
              if (context.mounted) await showError(context, e);
            }
          },
        ),
      ),
    );
  }
}

class _SettingsForm extends StatefulWidget {
  const _SettingsForm({
    super.key,
    required this.settings,
    required this.onSave,
  });
  final RestaurantSettings settings;
  final Future<void> Function(RestaurantSettings) onSave;
  @override
  State<_SettingsForm> createState() => _SettingsFormState();
}

class _SettingsFormState extends State<_SettingsForm> {
  late final TextEditingController restaurantName;
  late final TextEditingController phone;
  late final TextEditingController address;
  late final TextEditingController footer;
  late final TextEditingController serviceChargePercent;
  late final TextEditingController serviceTaxPercent;
  late final TextEditingController takeawayCharge;
  late final TextEditingController roundingIncrement;
  late final TextEditingController discountReasonThreshold;
  late bool serviceChargeEnabled;
  late bool serviceChargeDineIn;
  late bool serviceChargeTakeaway;
  late bool serviceTaxEnabled;
  late bool takeawayChargeEnabled;
  late bool roundingEnabled;

  @override
  void initState() {
    super.initState();
    final s = widget.settings;
    restaurantName = TextEditingController(text: s.restaurantName);
    phone = TextEditingController(text: s.phone);
    address = TextEditingController(text: s.address);
    footer = TextEditingController(text: s.receiptFooter);
    serviceChargePercent = TextEditingController(
      text: '${s.serviceChargePercent}',
    );
    serviceTaxPercent = TextEditingController(text: '${s.serviceTaxPercent}');
    takeawayCharge = TextEditingController(
      text: (s.takeawayChargeCents / 100).toStringAsFixed(2),
    );
    roundingIncrement = TextEditingController(
      text: '${s.roundingIncrementCents}',
    );
    discountReasonThreshold = TextEditingController(
      text: '${s.discountReasonThresholdPercent}',
    );
    serviceChargeEnabled = s.serviceChargeEnabled;
    serviceChargeDineIn = s.serviceChargeDineIn;
    serviceChargeTakeaway = s.serviceChargeTakeaway;
    serviceTaxEnabled = s.serviceTaxEnabled;
    takeawayChargeEnabled = s.takeawayChargeEnabled;
    roundingEnabled = s.roundingEnabled;
  }

  @override
  void dispose() {
    restaurantName.dispose();
    phone.dispose();
    address.dispose();
    footer.dispose();
    serviceChargePercent.dispose();
    serviceTaxPercent.dispose();
    takeawayCharge.dispose();
    roundingIncrement.dispose();
    discountReasonThreshold.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ListView(
    padding: const EdgeInsets.all(16),
    children: [
      _section(context, 'Restaurant profile', [
        TextField(
          controller: restaurantName,
          decoration: const InputDecoration(labelText: 'Restaurant name'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: phone,
          decoration: const InputDecoration(labelText: 'Phone'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: address,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'Address'),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: footer,
          maxLines: 2,
          decoration: const InputDecoration(labelText: 'Receipt footer'),
        ),
      ]),
      const SizedBox(height: 12),
      _section(context, 'Billing rules', [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Service charge enabled'),
          value: serviceChargeEnabled,
          onChanged: (v) => setState(() => serviceChargeEnabled = v),
        ),
        TextField(
          controller: serviceChargePercent,
          enabled: serviceChargeEnabled,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Service charge %'),
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Apply service charge to dine-in'),
          value: serviceChargeDineIn,
          onChanged: serviceChargeEnabled
              ? (v) => setState(() => serviceChargeDineIn = v ?? true)
              : null,
        ),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Apply service charge to takeaway'),
          value: serviceChargeTakeaway,
          onChanged: serviceChargeEnabled
              ? (v) => setState(() => serviceChargeTakeaway = v ?? false)
              : null,
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Service tax enabled'),
          value: serviceTaxEnabled,
          onChanged: (v) => setState(() => serviceTaxEnabled = v),
        ),
        TextField(
          controller: serviceTaxPercent,
          enabled: serviceTaxEnabled,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Service tax %'),
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Takeaway charge enabled'),
          value: takeawayChargeEnabled,
          onChanged: (v) => setState(() => takeawayChargeEnabled = v),
        ),
        TextField(
          controller: takeawayCharge,
          enabled: takeawayChargeEnabled,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: const InputDecoration(labelText: 'Takeaway charge (MYR)'),
        ),
        const Divider(),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Rounding enabled'),
          value: roundingEnabled,
          onChanged: (v) => setState(() => roundingEnabled = v),
        ),
        TextField(
          controller: roundingIncrement,
          enabled: roundingEnabled,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Rounding increment (cents)',
          ),
        ),
        const SizedBox(height: 10),
        const Text('Discount presets: 0%, 10%, 50%, 100%'),
        const SizedBox(height: 8),
        TextField(
          controller: discountReasonThreshold,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Discount reason required from %',
          ),
        ),
      ]),
      const SizedBox(height: 12),
      _section(context, 'Workflow summary', const [
        Text('• Customer QR orders have a five-minute review window.'),
        Text('• Currency is MYR.'),
        Text('• Kitchen controls Ready / Served state.'),
        Text(
          '• A 100% discount is complimentary and zeros added charges/rounding.',
        ),
      ]),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerRight,
        child: FilledButton.icon(
          onPressed: _save,
          icon: const Icon(Icons.save),
          label: const Text('Save Settings'),
        ),
      ),
    ],
  );

  Widget _section(BuildContext context, String title, List<Widget> children) =>
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(title, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              ...children,
            ],
          ),
        ),
      );

  Future<void> _save() => widget.onSave(
    RestaurantSettings(
      restaurantName: restaurantName.text.trim(),
      phone: phone.text.trim(),
      address: address.text.trim(),
      receiptFooter: footer.text.trim(),
      serviceChargeEnabled: serviceChargeEnabled,
      serviceChargePercent: double.tryParse(serviceChargePercent.text) ?? 0,
      serviceChargeDineIn: serviceChargeDineIn,
      serviceChargeTakeaway: serviceChargeTakeaway,
      serviceTaxEnabled: serviceTaxEnabled,
      serviceTaxPercent: double.tryParse(serviceTaxPercent.text) ?? 0,
      takeawayChargeEnabled: takeawayChargeEnabled,
      takeawayChargeCents: ((double.tryParse(takeawayCharge.text) ?? 0) * 100)
          .round(),
      roundingEnabled: roundingEnabled,
      roundingIncrementCents: int.tryParse(roundingIncrement.text) ?? 5,
      discountReasonThresholdPercent:
          int.tryParse(discountReasonThreshold.text) ?? 50,
    ),
  );
}
