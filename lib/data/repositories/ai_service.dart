import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_ai/firebase_ai.dart';
import 'package:firebase_core/firebase_core.dart';

import '../../core/constants/app_constants.dart';
import '../../domain/models/models.dart';

class FoodHubAiService {
  FoodHubAiService(this.db);
  final FirebaseFirestore db;

  Future<String> ask({
    required String question,
    required String customerUid,
    required String qrToken,
  }) async {
    if (question.trim().isEmpty) throw StateError('Enter a question first.');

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

    final menuContext = menu
        .map(
          (m) =>
              '- ${m.name}: RM ${(m.priceCents / 100).toStringAsFixed(2)}; ${m.description}; available=${m.available}',
        )
        .join('\n');
    final orderContext = orders
        .map(
          (o) =>
              '- order ${o.id}: source=${o.source.name}, status=${o.effectiveStatus().name}, table=${o.tableNumber ?? '-'}',
        )
        .join('\n');

    final aiApp = Firebase.app(AppConstants.aiAppName);
    final model = FirebaseAI.googleAI(app: aiApp).generativeModel(
      model: 'gemini-3.7-flash',
      systemInstruction: Content.system(
        'You are Ask FoodHub, a read-only restaurant assistant. '
        'Use only the FoodHub menu and current-customer order context supplied in the prompt as factual truth. '
        'Do not invent menu items, prices, availability, order status, ingredients, or allergens. '
        'If ingredient/allergen information is absent, say that FoodHub does not have that information and recommend checking with restaurant staff. '
        'Never claim that you submitted, edited, confirmed, cancelled, paid, or otherwise changed an order.',
      ),
    );

    final response = await model.generateContent([
      Content.text('''
FOODHUB AVAILABLE MENU
$menuContext

CURRENT CUSTOMER ORDERS FOR THIS QR SESSION
${orderContext.isEmpty ? '(none)' : orderContext}

CUSTOMER QUESTION
${question.trim()}
'''),
    ]);
    return response.text?.trim().isNotEmpty == true
        ? response.text!.trim()
        : 'FoodHub AI did not return a text answer.';
  }
}
