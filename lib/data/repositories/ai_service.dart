import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/models/models.dart';

class FoodHubAiService {
  FoodHubAiService(this.db);

  final FirebaseFirestore db;

  static const String _primaryModel = 'gemini-3.6-flash';

  static const String _systemInstruction =
      'You are Ask FoodHub, a read-only restaurant assistant. '
      'Use only the FoodHub menu and current-customer order context '
      'supplied in the prompt as factual truth. '
      'Do not invent menu items, prices, availability, order status, '
      'ingredients, or allergens. '
      'If ingredient or allergen information is absent, say that FoodHub '
      'does not have that information and recommend checking with '
      'restaurant staff. '
      'Never claim that you submitted, edited, confirmed, cancelled, paid, '
      'or otherwise changed an order.';

  Future<String> ask({
    required String question,
    required String customerUid,
    required String qrToken,
  }) async {
    final trimmedQuestion = question.trim();

    if (trimmedQuestion.isEmpty) {
      throw StateError('Enter a question first.');
    }

    final menuSnap = await db
        .collection('menuItems')
        .where('available', isEqualTo: true)
        .get();

    final menu = menuSnap.docs.map(MenuItem.fromDoc).toList();

    final orderSnap = await db
        .collection('orders')
        .where('customerUid', isEqualTo: customerUid)
        .get();

    final orders = orderSnap.docs
        .map(FoodOrder.fromDoc)
        .where((order) => order.qrToken == qrToken)
        .toList();

    final menuContext = menu.isEmpty
        ? '(no available menu items)'
        : menu
              .map(
                (m) =>
                    '- ${m.name}: '
                    'RM ${(m.priceCents / 100).toStringAsFixed(2)}; '
                    '${m.description}; '
                    'available=${m.available}',
              )
              .join('\n');

    final orderContext = orders.isEmpty
        ? '(none)'
        : orders
              .map(
                (o) =>
                    '- order ${o.id}: '
                    'source=${o.source.name}, '
                    'status=${o.effectiveStatus().name}, '
                    'table=${o.tableNumber ?? '-'}',
              )
              .join('\n');

    final prompt =
        '''
FOODHUB AVAILABLE MENU
$menuContext

CURRENT CUSTOMER ORDERS FOR THIS QR SESSION
$orderContext

CUSTOMER QUESTION
$trimmedQuestion
''';

    return _generateWithRetry(prompt);
  }

  Future<String> _generateWithRetry(String prompt) async {
    final aiApp = Firebase.app(AppConstants.aiAppName);

    final model = FirebaseAI.googleAI(app: aiApp).generativeModel(
      model: _primaryModel,
      systemInstruction: Content.system(_systemInstruction),
    );

    const maximumAttempts = 3;

    for (var attempt = 1; attempt <= maximumAttempts; attempt++) {
      try {
        final response = await model.generateContent([Content.text(prompt)]);

        final text = response.text?.trim();

        if (text == null || text.isEmpty) {
          return 'Ask FoodHub could not generate an answer. '
              'Please try again.';
        }

        return text;
      } on ServerException {
        if (attempt == maximumAttempts) {
          throw const AskFoodHubTemporarilyUnavailableException();
        }

        final delay = switch (attempt) {
          1 => const Duration(milliseconds: 800),
          2 => const Duration(milliseconds: 1600),
          _ => const Duration(milliseconds: 2400),
        };

        await Future<void>.delayed(delay);
      } on QuotaExceeded {
        throw const AskFoodHubQuotaException();
      }
    }

    throw const AskFoodHubTemporarilyUnavailableException();
  }
}

class AskFoodHubTemporarilyUnavailableException implements Exception {
  const AskFoodHubTemporarilyUnavailableException();

  @override
  String toString() {
    return 'Ask FoodHub is temporarily busy. '
        'Please try again in a moment.';
  }
}

class AskFoodHubQuotaException implements Exception {
  const AskFoodHubQuotaException();

  @override
  String toString() {
    return 'Ask FoodHub has reached its current usage limit. '
        'Please try again later.';
  }
}
