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
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Settings saved.')),
                );
              }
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
  late TimeOfDay closingTime;

  @override
  void initState() {
    super.initState();
    final settings = widget.settings;
    restaurantName = TextEditingController(text: settings.restaurantName);
    phone = TextEditingController(text: settings.phone);
    address = TextEditingController(text: settings.address);
    footer = TextEditingController(text: settings.receiptFooter);
    serviceChargePercent = TextEditingController(
      text: '${settings.serviceChargePercent}',
    );
    serviceTaxPercent = TextEditingController(
      text: '${settings.serviceTaxPercent}',
    );
    takeawayCharge = TextEditingController(
      text: (settings.takeawayChargeCents / 100).toStringAsFixed(2),
    );
    roundingIncrement = TextEditingController(
      text: '${settings.roundingIncrementCents}',
    );
    discountReasonThreshold = TextEditingController(
      text: '${settings.discountReasonThresholdPercent}',
    );
    serviceChargeEnabled = settings.serviceChargeEnabled;
    serviceChargeDineIn = settings.serviceChargeDineIn;
    serviceChargeTakeaway = settings.serviceChargeTakeaway;
    serviceTaxEnabled = settings.serviceTaxEnabled;
    takeawayChargeEnabled = settings.takeawayChargeEnabled;
    roundingEnabled = settings.roundingEnabled;
    closingTime = TimeOfDay(
      hour: settings.closingTimeMinutes ~/ 60,
      minute: settings.closingTimeMinutes % 60,
    );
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

  RestaurantSettings get _currentSettings => RestaurantSettings(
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
    closingTimeMinutes: closingTime.hour * 60 + closingTime.minute,
  );

  bool _sameSettings(RestaurantSettings a, RestaurantSettings b) {
    final left = a.toMap();
    final right = b.toMap();
    if (left.length != right.length) return false;
    for (final entry in left.entries) {
      if (right[entry.key] != entry.value) return false;
    }
    return true;
  }

  bool get _hasValidInput {
    if (restaurantName.text.trim().isEmpty) return false;
    final serviceCharge = double.tryParse(serviceChargePercent.text);
    final serviceTax = double.tryParse(serviceTaxPercent.text);
    final takeaway = double.tryParse(takeawayCharge.text);
    final rounding = int.tryParse(roundingIncrement.text);
    final threshold = int.tryParse(discountReasonThreshold.text);

    if (serviceCharge == null ||
        serviceCharge < 0 ||
        serviceTax == null ||
        serviceTax < 0 ||
        takeaway == null ||
        takeaway < 0 ||
        rounding == null ||
        rounding < 0 ||
        threshold == null ||
        threshold < 0 ||
        threshold > 100) {
      return false;
    }
    return true;
  }

  bool get _canSave =>
      _hasValidInput && !_sameSettings(widget.settings, _currentSettings);

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final horizontalPadding = constraints.maxWidth < 600 ? 12.0 : 18.0;
        final wide = constraints.maxWidth >= 920;

        final profile = _SettingsSection(
          title: 'Restaurant Profile',
          icon: Icons.storefront_outlined,
          subtitle: 'Details used by FoodHub and transaction receipts.',
          children: [
            TextField(
              controller: restaurantName,
              textCapitalization: TextCapitalization.words,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.restaurant_outlined),
                labelText: 'Restaurant name',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: phone,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.phone_outlined),
                labelText: 'Phone',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: address,
              maxLines: 2,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.location_on_outlined),
                labelText: 'Address',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: footer,
              minLines: 2,
              maxLines: 3,
              decoration: const InputDecoration(
                prefixIcon: Icon(Icons.receipt_long_outlined),
                labelText: 'Receipt footer',
              ),
              onChanged: (_) => setState(() {}),
            ),
            const SizedBox(height: 10),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.schedule_outlined),
              title: const Text('Shop closing time'),
              subtitle: Text(closingTime.format(context)),
              trailing: const Icon(Icons.edit_outlined),
              onTap: _pickClosingTime,
            ),
          ],
        );

        final charges = _SettingsSection(
          title: 'Charges & Tax',
          icon: Icons.calculate_outlined,
          subtitle: 'Configure automatic charges applied during checkout.',
          children: [
            _SettingSwitch(
              title: 'Service charge',
              subtitle: serviceChargeEnabled
                  ? 'Enabled at ${serviceChargePercent.text.trim()}%'
                  : 'Disabled',
              value: serviceChargeEnabled,
              onChanged: (value) =>
                  setState(() => serviceChargeEnabled = value),
            ),
            if (serviceChargeEnabled) ...[
              const SizedBox(height: 8),
              TextField(
                controller: serviceChargePercent,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Service charge %',
                  suffixText: '%',
                ),
                onChanged: (_) => setState(() {}),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Apply to dine-in'),
                value: serviceChargeDineIn,
                onChanged: (value) =>
                    setState(() => serviceChargeDineIn = value ?? true),
              ),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Apply to takeaway'),
                value: serviceChargeTakeaway,
                onChanged: (value) =>
                    setState(() => serviceChargeTakeaway = value ?? false),
              ),
            ],
            const Divider(height: 24),
            _SettingSwitch(
              title: 'Service tax',
              subtitle: serviceTaxEnabled
                  ? 'Enabled at ${serviceTaxPercent.text.trim()}%'
                  : 'Disabled',
              value: serviceTaxEnabled,
              onChanged: (value) => setState(() => serviceTaxEnabled = value),
            ),
            if (serviceTaxEnabled) ...[
              const SizedBox(height: 8),
              TextField(
                controller: serviceTaxPercent,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Service tax %',
                  suffixText: '%',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const Divider(height: 24),
            _SettingSwitch(
              title: 'Takeaway charge',
              subtitle: takeawayChargeEnabled
                  ? 'Fixed takeaway charge enabled'
                  : 'Disabled',
              value: takeawayChargeEnabled,
              onChanged: (value) =>
                  setState(() => takeawayChargeEnabled = value),
            ),
            if (takeawayChargeEnabled) ...[
              const SizedBox(height: 8),
              TextField(
                controller: takeawayCharge,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Takeaway charge',
                  prefixText: 'RM ',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
          ],
        );

        final settlement = _SettingsSection(
          title: 'Rounding & Discounts',
          icon: Icons.tune_outlined,
          subtitle: 'Control final bill rounding and discount review rules.',
          children: [
            _SettingSwitch(
              title: 'Rounding',
              subtitle: roundingEnabled
                  ? 'Round the final bill using the configured increment'
                  : 'Disabled',
              value: roundingEnabled,
              onChanged: (value) => setState(() => roundingEnabled = value),
            ),
            if (roundingEnabled) ...[
              const SizedBox(height: 8),
              TextField(
                controller: roundingIncrement,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Rounding increment',
                  suffixText: 'cents',
                ),
                onChanged: (_) => setState(() {}),
              ),
            ],
            const Divider(height: 24),
            const Text(
              'Discount presets',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            const Text('0%, 10%, 50%, 100%'),
            const SizedBox(height: 12),
            TextField(
              controller: discountReasonThreshold,
              keyboardType: TextInputType.number,
              decoration: const InputDecoration(
                labelText: 'Reason required from',
                suffixText: '% discount',
              ),
              onChanged: (_) => setState(() {}),
            ),
          ],
        );

        final workflow = const _SettingsSection(
          title: 'Workflow Summary',
          icon: Icons.rule_outlined,
          subtitle: 'Current operating rules used across FoodHub.',
          children: [
            _WorkflowItem(
              icon: Icons.timer_outlined,
              text: 'Customer QR orders have a five-minute review window.',
            ),
            _WorkflowItem(
              icon: Icons.currency_exchange_outlined,
              text: 'Currency is MYR.',
            ),
            _WorkflowItem(
              icon: Icons.soup_kitchen_outlined,
              text: 'Kitchen controls Ready / Served state.',
            ),
            _WorkflowItem(
              icon: Icons.percent_outlined,
              text:
                  'A 100% discount is complimentary and zeros added charges/rounding.',
            ),
          ],
        );

        return SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(
            horizontalPadding,
            16,
            horizontalPadding,
            28,
          ),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 1280),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _SettingsOverview(
                    restaurantName: restaurantName.text.trim(),
                    closingTime: closingTime,
                    serviceChargeEnabled: serviceChargeEnabled,
                    serviceTaxEnabled: serviceTaxEnabled,
                    takeawayChargeEnabled: takeawayChargeEnabled,
                    roundingEnabled: roundingEnabled,
                  ),
                  const SizedBox(height: 16),
                  if (wide)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Column(
                            children: [
                              profile,
                              const SizedBox(height: 12),
                              workflow,
                            ],
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            children: [
                              charges,
                              const SizedBox(height: 12),
                              settlement,
                            ],
                          ),
                        ),
                      ],
                    )
                  else ...[
                    profile,
                    const SizedBox(height: 12),
                    charges,
                    const SizedBox(height: 12),
                    settlement,
                    const SizedBox(height: 12),
                    workflow,
                  ],
                  const SizedBox(height: 18),
                  Align(
                    alignment: wide ? Alignment.centerRight : Alignment.center,
                    child: SizedBox(
                      width: wide ? null : double.infinity,
                      child: FilledButton.icon(
                        onPressed: _canSave ? _save : null,
                        icon: const Icon(Icons.save_outlined),
                        label: const Text('Save Settings'),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickClosingTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: closingTime,
    );
    if (picked != null && mounted) {
      setState(() => closingTime = picked);
    }
  }

  Future<void> _save() => widget.onSave(_currentSettings);
}

class _SettingsOverview extends StatelessWidget {
  const _SettingsOverview({
    required this.restaurantName,
    required this.closingTime,
    required this.serviceChargeEnabled,
    required this.serviceTaxEnabled,
    required this.takeawayChargeEnabled,
    required this.roundingEnabled,
  });

  final String restaurantName;
  final TimeOfDay closingTime;
  final bool serviceChargeEnabled;
  final bool serviceTaxEnabled;
  final bool takeawayChargeEnabled;
  final bool roundingEnabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: scheme.primaryContainer,
        borderRadius: BorderRadius.circular(20),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 760;

          final title = Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: scheme.primary,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(Icons.settings_outlined, color: scheme.onPrimary),
              ),
              const SizedBox(width: 13),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      restaurantName.isEmpty
                          ? 'Restaurant Settings'
                          : restaurantName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Closes at ${closingTime.format(context)} · MYR',
                      style: TextStyle(color: scheme.onPrimaryContainer),
                    ),
                  ],
                ),
              ),
            ],
          );

          final badges = Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              _SettingsStatusBadge(
                label: 'Service charge',
                enabled: serviceChargeEnabled,
              ),
              _SettingsStatusBadge(
                label: 'Service tax',
                enabled: serviceTaxEnabled,
              ),
              _SettingsStatusBadge(
                label: 'Takeaway fee',
                enabled: takeawayChargeEnabled,
              ),
              _SettingsStatusBadge(label: 'Rounding', enabled: roundingEnabled),
            ],
          );

          if (compact) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [title, const SizedBox(height: 14), badges],
            );
          }

          return Row(
            children: [
              Expanded(child: title),
              const SizedBox(width: 18),
              Flexible(child: badges),
            ],
          );
        },
      ),
    );
  }
}

class _SettingsStatusBadge extends StatelessWidget {
  const _SettingsStatusBadge({required this.label, required this.enabled});

  final String label;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            enabled ? Icons.check_circle_outline : Icons.remove_circle_outline,
            size: 16,
            color: enabled ? scheme.primary : scheme.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text('$label · ${enabled ? 'On' : 'Off'}'),
        ],
      ),
    );
  }
}

class _SettingsSection extends StatelessWidget {
  const _SettingsSection({
    required this.title,
    required this.icon,
    required this.subtitle,
    required this.children,
  });

  final String title;
  final IconData icon;
  final String subtitle;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: scheme.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(icon, size: 20, color: scheme.onPrimaryContainer),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleMedium
                            ?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const Divider(height: 24),
            ...children,
          ],
        ),
      ),
    );
  }
}

class _SettingSwitch extends StatelessWidget {
  const _SettingSwitch({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    contentPadding: EdgeInsets.zero,
    title: Text(title),
    subtitle: Text(subtitle),
    value: value,
    onChanged: onChanged,
  );
}

class _WorkflowItem extends StatelessWidget {
  const _WorkflowItem({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 18, color: scheme.primary),
          const SizedBox(width: 9),
          Expanded(child: Text(text)),
        ],
      ),
    );
  }
}
