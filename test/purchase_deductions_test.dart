import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/storage/codecs.dart';
import 'package:rubberlink_flutter/models/purchase.dart';
import 'package:rubberlink_flutter/models/sale.dart';
import 'package:rubberlink_flutter/screens/grower/add_purchase_sheet.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';

void main() {
  final purchases = PurchaseService.instance;
  final inventory = GrowerInventoryService.instance;
  setUp(() {
    purchases.clearAll();
    inventory.clearAll();
  });

  test('kg cuts lower the paid weight; the lot holds the paid weight', () {
    final p = purchases.recordPurchase(
      seller: 'Mohan Debnath',
      productType: 'RSS 4',
      kg: 120,
      rate: 178,
      deductions: const [
        SaleDeduction(kind: DeductionKind.kg, reason: 'Moisture', amount: 2),
        SaleDeduction(
          kind: DeductionKind.money,
          reason: 'Quality',
          amount: 200,
        ),
      ],
    );
    expect(p.paidKg, 118);
    expect(p.amount, 118 * 178 - 200);
    expect(inventory.stockById(p.stockId!)!.quantity, 118);
  });

  test('due date can be any day after the purchase, not before', () {
    final p = purchases.recordPurchase(
      seller: 'S',
      productType: 'RSS 4',
      kg: 10,
      rate: 100,
      date: DateTime(2026, 11, 10),
      dueDate: DateTime(2026, 11, 30),
      addToStock: false,
    );
    expect(p.dueDate, DateTime(2026, 11, 30));
    expect(
      () => purchases.recordPurchase(
        seller: 'S',
        productType: 'RSS 4',
        kg: 10,
        rate: 100,
        date: DateTime(2026, 11, 10),
        dueDate: DateTime(2026, 11, 1),
        addToStock: false,
      ),
      throwsStateError,
    );
  });

  test('cuts bigger than the purchase are refused', () {
    expect(
      () => purchases.recordPurchase(
        seller: 'S',
        productType: 'RSS 4',
        kg: 10,
        rate: 100,
        deductions: const [
          SaleDeduction(kind: DeductionKind.kg, reason: 'Moisture', amount: 10),
        ],
      ),
      throwsStateError,
    );
  });

  test('deductions survive saving', () {
    final p = purchases.recordPurchase(
      seller: 'S',
      productType: 'RSS 4',
      kg: 50,
      rate: 180,
      deductions: const [
        SaleDeduction(kind: DeductionKind.kg, reason: 'Moisture', amount: 1.5),
      ],
      addToStock: false,
    );
    final back = purchaseFromJson(
      Map<String, dynamic>.from(
        jsonDecode(jsonEncode(purchaseToJson(p))) as Map,
      ),
    );
    expect(back.paidKg, 48.5);
    expect(back.amount, p.amount);
  });

  testWidgets('Add purchase: rubber with a kg cut, payment, bill, save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    Purchase? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showAddPurchaseSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3 · Rubber'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Mohan Debnath'),
      'Test Seller',
    );
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '120');
    await tester.enterText(fields.at(2), '178');
    await tester.pumpAndSettle();

    await tester.tap(find.text('+ Add deduction'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '2');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('120 − 2 = 118 kg'), findsOneWidget);

    await tester.tap(find.text('Next · Payment'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('30 days'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Review bill'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 3 · Check the bill'), findsOneWidget);

    await tester.tap(find.text('Save only'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.seller, 'Test Seller');
    expect(result!.paidKg, 118);
    expect(result!.amount, 118 * 178);
    expect(result!.paid, 0);
    expect(inventory.stockById(result!.stockId!)!.quantity, 118);
  });
}
