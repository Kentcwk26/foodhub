import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../core/utils/money.dart';
import '../../domain/models/models.dart';
import '../../providers/providers.dart';
import 'staff_helpers.dart';

Future<void> showReceiptPreview(
  BuildContext context, {
  required TransactionRecord transaction,
  RestaurantSettings? settingsOverride,
}) async {
  await Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => ReceiptPreviewScreen(
        transaction: transaction,
        settingsOverride: settingsOverride,
      ),
    ),
  );
}

class ReceiptPreviewScreen extends ConsumerStatefulWidget {
  const ReceiptPreviewScreen({
    super.key,
    required this.transaction,
    this.settingsOverride,
  });

  final TransactionRecord transaction;
  final RestaurantSettings? settingsOverride;

  @override
  ConsumerState<ReceiptPreviewScreen> createState() =>
      _ReceiptPreviewScreenState();
}

class _ReceiptPreviewScreenState extends ConsumerState<ReceiptPreviewScreen> {
  late final Future<_ReceiptDetails> _detailsFuture;
  bool _printing = false;

  @override
  void initState() {
    super.initState();
    _detailsFuture = _loadReceiptDetails();
  }

  Future<_ReceiptDetails> _loadReceiptDetails() async {
    final db = ref.read(firestoreProvider);

    final orders = await Future.wait(
      widget.transaction.orderIds.map((orderId) async {
        final orderRef = db.collection('orders').doc(orderId);
        final orderDoc = await orderRef.get();
        final itemsSnapshot = await orderRef.collection('items').get();

        final order = orderDoc.exists ? FoodOrder.fromDoc(orderDoc) : null;
        final items = itemsSnapshot.docs.map(OrderItem.fromDoc).toList();

        return _ReceiptOrder(orderId: orderId, order: order, items: items);
      }),
    );

    return _ReceiptDetails(orders: orders);
  }

  ReceiptProfile _profile(RestaurantSettings liveSettings) {
    return widget.transaction.receiptProfile ??
        ReceiptProfile.fromSettings(widget.settingsOverride ?? liveSettings);
  }

  Future<void> _printReceipt(
    _ReceiptDetails details,
    ReceiptProfile profile,
  ) async {
    setState(() => _printing = true);
    try {
      await Printing.layoutPdf(
        onLayout: (_) => _buildReceiptPdf(
          transaction: widget.transaction,
          details: details,
          profile: profile,
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Could not print receipt: $e')));
      }
    } finally {
      if (mounted) setState(() => _printing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final liveSettings =
        ref.watch(settingsProvider).value ?? const RestaurantSettings();
    final profile = _profile(liveSettings);
    final scheme = Theme.of(context).colorScheme;

    return FutureBuilder<_ReceiptDetails>(
      future: _detailsFuture,
      builder: (context, snapshot) {
        final details = snapshot.data;
        final ready = details != null && !snapshot.hasError;

        return Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            leadingWidth: 48,
            leading: IconButton(
              tooltip: 'Back',
              onPressed: _printing ? null : () => Navigator.of(context).pop(),
              icon: const Icon(Icons.arrow_back),
            ),
            titleSpacing: 4,
            title: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('Receipt Preview'),
                Text(
                  'Receipt ${_shortId(widget.transaction.id)}',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontWeight: FontWeight.w400,
                  ),
                ),
              ],
            ),
            actions: [
              Container(
                margin: const EdgeInsets.only(right: 12),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.check_circle,
                      size: 16,
                      color: scheme.onPrimaryContainer,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Paid',
                      style: TextStyle(
                        color: scheme.onPrimaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          body: Container(
            color: scheme.surfaceContainerLowest,
            child: snapshot.connectionState != ConnectionState.done
                ? const Center(child: CircularProgressIndicator())
                : snapshot.hasError
                ? _ReceiptLoadError(error: snapshot.error)
                : SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 20, 16, 28),
                    child: Center(
                      child: _ReceiptPaper(
                        transaction: widget.transaction,
                        details: details!,
                        profile: profile,
                      ),
                    ),
                  ),
          ),
          bottomNavigationBar: SafeArea(
            top: false,
            child: Material(
              color: scheme.surface,
              elevation: 8,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final compact = constraints.maxWidth < 620;
                    final buttons = Row(
                      mainAxisSize: compact
                          ? MainAxisSize.max
                          : MainAxisSize.min,
                      children: [
                        if (compact)
                          Expanded(
                            child: OutlinedButton(
                              onPressed: _printing
                                  ? null
                                  : () => Navigator.of(context).pop(),
                              child: const Text('Done'),
                            ),
                          )
                        else
                          OutlinedButton(
                            onPressed: _printing
                                ? null
                                : () => Navigator.of(context).pop(),
                            child: const Text('Done'),
                          ),
                        const SizedBox(width: 8),
                        if (compact)
                          Expanded(
                            flex: 2,
                            child: FilledButton.icon(
                              onPressed: !ready || _printing
                                  ? null
                                  : () => _printReceipt(details, profile),
                              icon: _printing
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(Icons.print_outlined),
                              label: Text(
                                _printing ? 'Opening...' : 'Print Receipt',
                              ),
                            ),
                          )
                        else
                          FilledButton.icon(
                            onPressed: !ready || _printing
                                ? null
                                : () => _printReceipt(details, profile),
                            icon: _printing
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : const Icon(Icons.print_outlined),
                            label: Text(
                              _printing
                                  ? 'Opening printer...'
                                  : 'Print Receipt',
                            ),
                          ),
                      ],
                    );

                    if (compact) return buttons;

                    return Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Review the receipt before sending it to the printer.',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ),
                        const SizedBox(width: 12),
                        buttons,
                      ],
                    );
                  },
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

class _ReceiptPaper extends StatelessWidget {
  const _ReceiptPaper({
    required this.transaction,
    required this.details,
    required this.profile,
  });

  final TransactionRecord transaction;
  final _ReceiptDetails details;
  final ReceiptProfile profile;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final billing = transaction.billing;

    return Container(
      width: 440,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 22),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: scheme.outlineVariant),
        boxShadow: [
          BoxShadow(
            color: scheme.shadow.withValues(alpha: 0.08),
            blurRadius: 18,
            offset: const Offset(0, 7),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            profile.restaurantName.trim().isEmpty
                ? 'FoodHub'
                : profile.restaurantName.trim(),
            textAlign: TextAlign.center,
            style: Theme.of(
              context,
            ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
          ),
          if (profile.address.trim().isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              profile.address.trim(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          if (profile.phone.trim().isNotEmpty) ...[
            const SizedBox(height: 2),
            Text(
              profile.phone.trim(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
          const SizedBox(height: 16),
          const Divider(height: 1),
          const SizedBox(height: 13),
          _ReceiptInfoRow(label: 'Receipt', value: _shortId(transaction.id)),
          _ReceiptInfoRow(
            label: 'Date',
            value: DateFormat(
              'dd MMM yyyy, h:mm a',
            ).format(transaction.createdAt),
          ),
          _ReceiptInfoRow(label: 'Cashier', value: transaction.staffName),
          _ReceiptInfoRow(
            label: 'Order',
            value: _displayOrderType(transaction.orderType),
          ),
          _ReceiptInfoRow(label: 'Location', value: details.locationSummary),
          if (details.customerSummary != null)
            _ReceiptInfoRow(label: 'Customer', value: details.customerSummary!),
          _ReceiptInfoRow(
            label: 'Payment',
            value: prettyEnum(transaction.paymentMethod),
          ),
          const SizedBox(height: 13),
          const Divider(height: 1),
          const SizedBox(height: 12),
          for (var index = 0; index < details.orders.length; index++) ...[
            _ReceiptOrderSection(
              receiptOrder: details.orders[index],
              showHeading: details.orders.length > 1,
            ),
            if (index != details.orders.length - 1) const Divider(height: 20),
          ],
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 10),
          _ReceiptMoneyRow(label: 'Subtotal', cents: billing.subtotalCents),
          if (billing.discountCents != 0)
            _ReceiptMoneyRow(
              label: billing.discountPercent > 0
                  ? 'Discount (${billing.discountPercent}%)'
                  : 'Discount',
              cents: -billing.discountCents,
            ),
          if (billing.serviceChargeCents != 0)
            _ReceiptMoneyRow(
              label: _percentageLabel(
                'Service charge',
                profile.serviceChargePercent,
              ),
              cents: billing.serviceChargeCents,
            ),
          if (billing.serviceTaxCents != 0)
            _ReceiptMoneyRow(
              label: _percentageLabel('Service tax', profile.serviceTaxPercent),
              cents: billing.serviceTaxCents,
            ),
          if (billing.takeawayChargeCents != 0)
            _ReceiptMoneyRow(
              label: 'Takeaway charge',
              cents: billing.takeawayChargeCents,
            ),
          if (billing.roundingCents != 0)
            _ReceiptMoneyRow(label: 'Rounding', cents: billing.roundingCents),
          const SizedBox(height: 8),
          const Divider(height: 1),
          const SizedBox(height: 8),
          _ReceiptMoneyRow(
            label: 'TOTAL',
            cents: billing.grandTotalCents,
            strong: true,
          ),
          if (transaction.paymentMethod == PaymentMethod.cash &&
              transaction.cashReceivedCents != null) ...[
            const SizedBox(height: 5),
            _ReceiptMoneyRow(
              label: 'Cash received',
              cents: transaction.cashReceivedCents!,
            ),
          ],
          if (transaction.paymentMethod == PaymentMethod.cash &&
              transaction.changeCents != null)
            _ReceiptMoneyRow(label: 'Change', cents: transaction.changeCents!),
          if ((billing.discountReason ?? '').trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              'Discount reason: ${billing.discountReason!.trim()}',
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ],
          if (profile.receiptFooter.trim().isNotEmpty) ...[
            const SizedBox(height: 18),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Text(
              profile.receiptFooter.trim(),
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ],
      ),
    );
  }
}

class _ReceiptOrderSection extends StatelessWidget {
  const _ReceiptOrderSection({
    required this.receiptOrder,
    required this.showHeading,
  });

  final _ReceiptOrder receiptOrder;
  final bool showHeading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final order = receiptOrder.order;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (showHeading) ...[
          Text(
            receiptOrder.locationLabel,
            style: Theme.of(
              context,
            ).textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w800),
          ),
          if ((order?.customerName ?? '').trim().isNotEmpty)
            Text(
              order!.customerName!.trim(),
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          const SizedBox(height: 8),
        ],
        if (receiptOrder.items.isEmpty)
          Text(
            'Order item details are unavailable.',
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
          )
        else
          for (final item in receiptOrder.items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 34,
                    child: Text(
                      '${item.quantity}×',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        if (item.modifiers.isNotEmpty ||
                            item.options.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            [
                              ...item.modifiers.map((value) => value.name),
                              ...item.options.map((value) => value.name),
                            ].join(' · '),
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(color: scheme.onSurfaceVariant),
                          ),
                        ],
                        if (item.notes.trim().isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            'Note: ${item.notes.trim()}',
                            style: Theme.of(context).textTheme.bodySmall
                                ?.copyWith(
                                  color: scheme.onSurfaceVariant,
                                  fontStyle: FontStyle.italic,
                                ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    formatMoney(item.lineTotalCents),
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ],
              ),
            ),
      ],
    );
  }
}

class _ReceiptInfoRow extends StatelessWidget {
  const _ReceiptInfoRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2.5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 82,
            child: Text(
              label,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );
  }
}

class _ReceiptMoneyRow extends StatelessWidget {
  const _ReceiptMoneyRow({
    required this.label,
    required this.cents,
    this.strong = false,
  });

  final String label;
  final int cents;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    final style = strong
        ? Theme.of(
            context,
          ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900)
        : Theme.of(context).textTheme.bodyMedium;

    return Padding(
      padding: EdgeInsets.symmetric(vertical: strong ? 3 : 2.5),
      child: Row(
        children: [
          Expanded(child: Text(label, style: style)),
          Text(_signedMoney(cents), style: style),
        ],
      ),
    );
  }
}

class _ReceiptLoadError extends StatelessWidget {
  const _ReceiptLoadError({required this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.error_outline, size: 42, color: scheme.error),
            const SizedBox(height: 10),
            const Text(
              'Could not load receipt details.',
              style: TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            Text('$error', textAlign: TextAlign.center),
          ],
        ),
      ),
    );
  }
}

class _ReceiptDetails {
  const _ReceiptDetails({required this.orders});

  final List<_ReceiptOrder> orders;

  String get locationSummary {
    final labels = <String>[];
    for (final order in orders) {
      final label = order.locationLabel;
      if (!labels.contains(label)) labels.add(label);
    }
    return labels.isEmpty ? 'Order' : labels.join(' + ');
  }

  String? get customerSummary {
    final names = <String>[];
    for (final receiptOrder in orders) {
      final name = receiptOrder.order?.customerName?.trim() ?? '';
      if (name.isNotEmpty && !names.contains(name)) names.add(name);
    }
    return names.isEmpty ? null : names.join(', ');
  }
}

class _ReceiptOrder {
  const _ReceiptOrder({
    required this.orderId,
    required this.order,
    required this.items,
  });

  final String orderId;
  final FoodOrder? order;
  final List<OrderItem> items;

  String get locationLabel {
    final value = order;
    if (value == null) return 'Order ${_shortId(orderId)}';
    if (value.source == OrderSource.takeaway) {
      final number = value.takeawayNumber;
      return number == null ? 'Takeaway' : 'Takeaway #$number';
    }
    final number = value.tableNumber ?? value.originTableNumber;
    return number == null ? 'Dine In' : 'Table $number';
  }
}

Future<Uint8List> _buildReceiptPdf({
  required TransactionRecord transaction,
  required _ReceiptDetails details,
  required ReceiptProfile profile,
}) async {
  final document = pw.Document();
  final billing = transaction.billing;

  document.addPage(
    pw.MultiPage(
      pageFormat: PdfPageFormat.roll80,
      margin: const pw.EdgeInsets.fromLTRB(12, 14, 12, 14),
      build: (context) => [
        pw.Text(
          profile.restaurantName.trim().isEmpty
              ? 'FoodHub'
              : profile.restaurantName.trim(),
          textAlign: pw.TextAlign.center,
          style: pw.TextStyle(fontSize: 15, fontWeight: pw.FontWeight.bold),
        ),
        if (profile.address.trim().isNotEmpty) ...[
          pw.SizedBox(height: 3),
          pw.Text(
            profile.address.trim(),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8.5),
          ),
        ],
        if (profile.phone.trim().isNotEmpty) ...[
          pw.SizedBox(height: 2),
          pw.Text(
            profile.phone.trim(),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8.5),
          ),
        ],
        pw.SizedBox(height: 9),
        pw.Divider(),
        _pdfInfoRow('Receipt', _shortId(transaction.id)),
        _pdfInfoRow(
          'Date',
          DateFormat('dd MMM yyyy, h:mm a').format(transaction.createdAt),
        ),
        _pdfInfoRow('Cashier', transaction.staffName),
        _pdfInfoRow('Order', _displayOrderType(transaction.orderType)),
        _pdfInfoRow('Location', details.locationSummary),
        if (details.customerSummary != null)
          _pdfInfoRow('Customer', details.customerSummary!),
        _pdfInfoRow('Payment', prettyEnum(transaction.paymentMethod)),
        pw.SizedBox(height: 6),
        pw.Divider(),
        for (var index = 0; index < details.orders.length; index++) ...[
          if (details.orders.length > 1) ...[
            pw.SizedBox(height: 5),
            pw.Text(
              details.orders[index].locationLabel,
              style: pw.TextStyle(
                fontSize: 9.5,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
            if ((details.orders[index].order?.customerName ?? '')
                .trim()
                .isNotEmpty)
              pw.Text(
                details.orders[index].order!.customerName!.trim(),
                style: const pw.TextStyle(fontSize: 8),
              ),
          ],
          for (final item in details.orders[index].items) _pdfItemRow(item),
          if (index != details.orders.length - 1) pw.Divider(),
        ],
        pw.SizedBox(height: 4),
        pw.Divider(),
        _pdfMoneyRow('Subtotal', billing.subtotalCents),
        if (billing.discountCents != 0)
          _pdfMoneyRow(
            billing.discountPercent > 0
                ? 'Discount (${billing.discountPercent}%)'
                : 'Discount',
            -billing.discountCents,
          ),
        if (billing.serviceChargeCents != 0)
          _pdfMoneyRow(
            _percentageLabel('Service charge', profile.serviceChargePercent),
            billing.serviceChargeCents,
          ),
        if (billing.serviceTaxCents != 0)
          _pdfMoneyRow(
            _percentageLabel('Service tax', profile.serviceTaxPercent),
            billing.serviceTaxCents,
          ),
        if (billing.takeawayChargeCents != 0)
          _pdfMoneyRow('Takeaway charge', billing.takeawayChargeCents),
        if (billing.roundingCents != 0)
          _pdfMoneyRow('Rounding', billing.roundingCents),
        pw.Divider(),
        _pdfMoneyRow('TOTAL', billing.grandTotalCents, strong: true),
        if (transaction.paymentMethod == PaymentMethod.cash &&
            transaction.cashReceivedCents != null)
          _pdfMoneyRow('Cash received', transaction.cashReceivedCents!),
        if (transaction.paymentMethod == PaymentMethod.cash &&
            transaction.changeCents != null)
          _pdfMoneyRow('Change', transaction.changeCents!),
        if ((billing.discountReason ?? '').trim().isNotEmpty) ...[
          pw.SizedBox(height: 5),
          pw.Text(
            'Discount reason: ${billing.discountReason!.trim()}',
            style: const pw.TextStyle(fontSize: 8),
          ),
        ],
        if (profile.receiptFooter.trim().isNotEmpty) ...[
          pw.SizedBox(height: 9),
          pw.Divider(),
          pw.SizedBox(height: 5),
          pw.Text(
            profile.receiptFooter.trim(),
            textAlign: pw.TextAlign.center,
            style: const pw.TextStyle(fontSize: 8.5),
          ),
        ],
      ],
    ),
  );

  return document.save();
}

pw.Widget _pdfInfoRow(String label, String value) {
  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 1.3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 44,
          child: pw.Text(label, style: const pw.TextStyle(fontSize: 7.8)),
        ),
        pw.Expanded(
          child: pw.Text(
            value,
            textAlign: pw.TextAlign.right,
            style: const pw.TextStyle(fontSize: 7.8),
          ),
        ),
      ],
    ),
  );
}

pw.Widget _pdfItemRow(OrderItem item) {
  final customizations = [
    ...item.modifiers.map((value) => value.name),
    ...item.options.map((value) => value.name),
  ];

  return pw.Padding(
    padding: const pw.EdgeInsets.symmetric(vertical: 3),
    child: pw.Row(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: [
        pw.SizedBox(
          width: 21,
          child: pw.Text(
            '${item.quantity}x',
            style: pw.TextStyle(fontSize: 8.5, fontWeight: pw.FontWeight.bold),
          ),
        ),
        pw.Expanded(
          child: pw.Column(
            crossAxisAlignment: pw.CrossAxisAlignment.start,
            children: [
              pw.Text(
                item.name,
                style: pw.TextStyle(
                  fontSize: 8.5,
                  fontWeight: pw.FontWeight.bold,
                ),
              ),
              if (customizations.isNotEmpty)
                pw.Text(
                  customizations.join(', '),
                  style: const pw.TextStyle(fontSize: 7.2),
                ),
              if (item.notes.trim().isNotEmpty)
                pw.Text(
                  'Note: ${item.notes.trim()}',
                  style: pw.TextStyle(
                    fontSize: 7.2,
                    fontStyle: pw.FontStyle.italic,
                  ),
                ),
            ],
          ),
        ),
        pw.SizedBox(width: 5),
        pw.Text(
          formatMoney(item.lineTotalCents),
          style: const pw.TextStyle(fontSize: 8.2),
        ),
      ],
    ),
  );
}

pw.Widget _pdfMoneyRow(String label, int cents, {bool strong = false}) {
  final style = pw.TextStyle(
    fontSize: strong ? 10 : 8.3,
    fontWeight: strong ? pw.FontWeight.bold : pw.FontWeight.normal,
  );
  return pw.Padding(
    padding: pw.EdgeInsets.symmetric(vertical: strong ? 2.2 : 1.4),
    child: pw.Row(
      children: [
        pw.Expanded(child: pw.Text(label, style: style)),
        pw.Text(_signedMoney(cents), style: style),
      ],
    ),
  );
}

String _displayOrderType(String orderType) {
  return switch (orderType) {
    'dineIn' => 'Dine In',
    'takeaway' => 'Takeaway',
    'dineIn+takeaway' => 'Dine In + Takeaway',
    _ => orderType,
  };
}

String _percentageLabel(String label, double percent) {
  if (percent <= 0) return label;
  final formatted = percent == percent.roundToDouble()
      ? percent.toStringAsFixed(0)
      : percent
            .toStringAsFixed(2)
            .replaceFirst(RegExp(r'0+$'), '')
            .replaceFirst(RegExp(r'\.$'), '');
  return '$label ($formatted%)';
}

String _signedMoney(int cents) {
  if (cents < 0) return '-${formatMoney(-cents)}';
  return formatMoney(cents);
}

String _shortId(String id) => id.length <= 10 ? id : id.substring(0, 10);
