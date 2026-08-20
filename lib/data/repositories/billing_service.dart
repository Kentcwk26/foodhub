import '../../core/utils/money.dart';
import '../../domain/models/models.dart';

class BillingService {
  const BillingService();

  BillingSnapshot calculate({
    required int subtotalCents,
    required RestaurantSettings settings,
    required bool takeaway,
    int discountPercent = 0,
    String? discountReason,
  }) {
    if (![0, 10, 50, 100].contains(discountPercent)) {
      throw ArgumentError('Unsupported discount preset: $discountPercent%');
    }
    if (discountPercent >= settings.discountReasonThresholdPercent &&
        (discountReason == null || discountReason.trim().isEmpty)) {
      throw StateError('A discount reason is required for this discount.');
    }

    final discountCents = (subtotalCents * discountPercent / 100).round();
    final discountedSubtotal = subtotalCents - discountCents;

    if (discountPercent == 100) {
      return BillingSnapshot(
        subtotalCents: subtotalCents,
        discountPercent: discountPercent,
        discountCents: discountCents,
        serviceChargeCents: 0,
        serviceTaxCents: 0,
        takeawayChargeCents: 0,
        roundingCents: 0,
        grandTotalCents: 0,
        discountReason: discountReason,
      );
    }

    // FoodHub takeaway pricing never adds a service charge. Takeaway orders
    // can still include the configured service tax and takeaway fee.
    final appliesServiceCharge =
        !takeaway &&
        settings.serviceChargeEnabled &&
        settings.serviceChargeDineIn;
    final serviceChargeCents = appliesServiceCharge
        ? (discountedSubtotal * settings.serviceChargePercent / 100).round()
        : 0;
    final serviceTaxCents = settings.serviceTaxEnabled
        ? (discountedSubtotal * settings.serviceTaxPercent / 100).round()
        : 0;
    final takeawayChargeCents = takeaway && settings.takeawayChargeEnabled
        ? settings.takeawayChargeCents
        : 0;

    final preRound =
        discountedSubtotal +
        serviceChargeCents +
        serviceTaxCents +
        takeawayChargeCents;
    final grandTotal = settings.roundingEnabled
        ? roundToIncrement(preRound, settings.roundingIncrementCents)
        : preRound;

    return BillingSnapshot(
      subtotalCents: subtotalCents,
      discountPercent: discountPercent,
      discountCents: discountCents,
      serviceChargeCents: serviceChargeCents,
      serviceTaxCents: serviceTaxCents,
      takeawayChargeCents: takeawayChargeCents,
      roundingCents: grandTotal - preRound,
      grandTotalCents: grandTotal,
      discountReason: discountReason,
    );
  }
}
