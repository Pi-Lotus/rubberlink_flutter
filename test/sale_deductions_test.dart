import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/storage/codecs.dart';
import 'package:rubberlink_flutter/models/sale.dart';
import 'package:rubberlink_flutter/screens/grower/record_sale_sheet.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';

void main() {
  final sales = SalesService.instance;
  setUp(sales.clearAll);

  group('deductions', () {
    test('kg cuts come off the weight, ₹ cuts off the amount', () {
      final s = sales.recordOutsideSale(
        buyer: 'Ratan Traders',
        productType: 'RSS 4',
        kg: 170,
        rate: 186,
        deductions: const [
          SaleDeduction(kind: DeductionKind.kg, reason: 'Moisture', amount: 3),
          SaleDeduction(
            kind: DeductionKind.kg,
            reason: 'Bag / tare',
            amount: 1.5,
          ),
          SaleDeduction(
            kind: DeductionKind.money,
            reason: 'Commission',
            amount: 150,
          ),
        ],
      );
      expect(s.kg, 170);
      expect(s.kgCut, 4.5);
      expect(s.paidKg, 165.5);
      expect(s.gross, 165.5 * 186);
      expect(s.cut, 150);
      expect(s.net, 165.5 * 186 - 150);
    });

    test('cuts that eat the whole sale are refused', () {
      expect(
        () => sales.recordOutsideSale(
          buyer: 'B',
          productType: 'RSS 4',
          kg: 10,
          rate: 100,
          deductions: const [
            SaleDeduction(
              kind: DeductionKind.kg,
              reason: 'Moisture',
              amount: 10,
            ),
          ],
        ),
        throwsStateError,
      );
      expect(
        () => sales.recordOutsideSale(
          buyer: 'B',
          productType: 'RSS 4',
          kg: 10,
          rate: 100,
          deductions: const [
            SaleDeduction(
              kind: DeductionKind.money,
              reason: 'Commission',
              amount: 1000,
            ),
          ],
        ),
        throwsStateError,
      );
    });

    test('a sale saved with the old single cut still loads', () {
      final old = saleFromJson({
        'id': 'x',
        'number': 'S-0001',
        'date': '2026-11-01T10:00:00.000',
        'buyer': 'Old Buyer',
        'type': 'RSS 4',
        'kg': 100,
        'rate': 180,
        'cut': 300,
        'cutReason': 'Moisture',
        'due': '2026-11-01T00:00:00.000',
      });
      expect(old.deductions.single.kind, DeductionKind.money);
      expect(old.deductions.single.reason, 'Moisture');
      expect(old.net, 100 * 180 - 300);
    });

    test('round trip keeps every deduction', () {
      final s = sales.recordOutsideSale(
        buyer: 'Trip Buyer',
        productType: 'RSS 4',
        kg: 50,
        rate: 180,
        deductions: const [
          SaleDeduction(kind: DeductionKind.kg, reason: 'Moisture', amount: 2),
        ],
      );
      final back = saleFromJson(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(saleToJson(s))) as Map),
      );
      expect(back.paidKg, 48);
      expect(back.net, s.net);
    });
  });

  group('due date', () {
    test('any day after the sale', () {
      final s = sales.recordOutsideSale(
        buyer: 'Due Buyer',
        productType: 'RSS 4',
        kg: 10,
        rate: 100,
        date: DateTime(2026, 11, 10),
        dueDate: DateTime(2026, 11, 25),
      );
      expect(s.dueDate, DateTime(2026, 11, 25));
      final t = sales.recordOutsideSale(
        buyer: 'Due Buyer',
        productType: 'RSS 4',
        kg: 10,
        rate: 100,
        date: DateTime(2026, 11, 10),
        dueInDays: 15,
      );
      expect(t.dueDate, DateTime(2026, 11, 25));
    });

    test('not before the sale', () {
      expect(
        () => sales.recordOutsideSale(
          buyer: 'Due Buyer',
          productType: 'RSS 4',
          kg: 10,
          rate: 100,
          date: DateTime(2026, 11, 10),
          dueDate: DateTime(2026, 11, 9),
        ),
        throwsStateError,
      );
    });
  });

  testWidgets('Record sale: rubber, a kg deduction, payment, bill, save', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    Sale? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async =>
                  result = await showRecordSaleSheet(context),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Step 1 of 3 · Rubber'), findsOneWidget);

    // No buyers yet: the name box shows.
    await tester.enterText(
      find.widgetWithText(TextField, 'Ratan Traders'),
      'Test Buyer',
    );
    final fields = find.byType(TextField);
    await tester.enterText(fields.at(1), '100'); // weighed
    await tester.enterText(fields.at(2), '200'); // price
    await tester.pumpAndSettle();

    // Add a 2 kg moisture cut.
    await tester.tap(find.text('+ Add deduction'));
    await tester.pumpAndSettle();
    expect(find.text('Weight (kg)'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, '2');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Add'));
    await tester.pumpAndSettle();
    expect(find.text('100 − 2 = 98 kg'), findsOneWidget);

    await tester.tap(find.text('Next · Payment'));
    await tester.pumpAndSettle();
    expect(find.text('Step 2 of 3 · Payment'), findsOneWidget);
    await tester.tap(find.text('Later'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15 days'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Review bill'));
    await tester.pumpAndSettle();
    expect(find.text('Step 3 of 3 · Check the bill'), findsOneWidget);
    expect(find.text('Moisture'), findsOneWidget);

    await tester.tap(find.text('Save only'));
    await tester.pumpAndSettle();

    expect(result, isNotNull);
    expect(result!.buyer, 'Test Buyer');
    expect(result!.paidKg, 98);
    expect(result!.net, 98 * 200);
    expect(result!.received, 0);
    final day = DateTime.now();
    expect(
      result!.dueDate,
      DateTime(day.year, day.month, day.day).add(const Duration(days: 15)),
    );
  });
}
