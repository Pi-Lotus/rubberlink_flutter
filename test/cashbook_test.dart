import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/formatters.dart';
import 'package:rubberlink_flutter/screens/grower/khata_page.dart';
import 'package:rubberlink_flutter/services/cashbook_service.dart';
import 'package:rubberlink_flutter/services/expense_service.dart';
import 'package:rubberlink_flutter/services/khata_report.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';
import 'package:rubberlink_flutter/services/tapper_service.dart';
import 'package:rubberlink_flutter/services/transport_service.dart';

void main() {
  final cash = CashbookService.instance;
  final sales = SalesService.instance;
  final purchases = PurchaseService.instance;
  final tappers = TapperService.instance;
  final expenses = ExpenseService.instance;

  setUp(() {
    cash.clearAll();
    sales.clearAll();
    purchases.clearAll();
    tappers.clearAll();
    expenses.clearAll();
    TransportService.instance.clearAll();
  });

  final now = DateTime.now();
  final thisMonth = DateTime(now.year, now.month);
  final lastMonth = DateTime(now.year, now.month - 1);

  /// Last month: +10,000 sale, −2,000 fertiliser.
  /// This month (day 1): +5,000 sale payment, −3,000 purchase, −1,200 wages.
  void seed() {
    sales.recordOutsideSale(
      buyer: 'Dealer A',
      productType: 'RSS 4',
      kg: 100,
      rate: 100,
      paidNow: 10000,
      date: DateTime(lastMonth.year, lastMonth.month, 10),
    );
    expenses.add(
      name: 'Fertiliser',
      amount: 2000,
      date: DateTime(lastMonth.year, lastMonth.month, 12),
    );
    final s = sales.recordOutsideSale(
      buyer: 'Dealer B',
      productType: 'RSS 5',
      kg: 50,
      rate: 100,
      date: DateTime(lastMonth.year, lastMonth.month, 20),
      dueInDays: 30,
    );
    sales.addPayment(
      s.id,
      amount: 5000,
      method: 'UPI',
      date: DateTime(thisMonth.year, thisMonth.month, 1, 9),
    );
    purchases.recordPurchase(
      seller: 'Grower C',
      productType: 'RSS 4',
      kg: 30,
      rate: 100,
      paidNow: 3000,
      addToStock: false,
      date: DateTime(thisMonth.year, thisMonth.month, 1),
    );
    final t = tappers.addTapper(name: 'Cash Tapper');
    tappers.pay(
      t.id,
      amount: 1200,
      method: 'Cash',
      date: DateTime(thisMonth.year, thisMonth.month, 1),
    );
  }

  group('cashbook numbers', () {
    test('made from payments, expenses and wages, with signs', () {
      seed();
      final list = cash.entries();
      // Oldest first; the three on day 1 may be in any order.
      expect(list.take(2).map((e) => e.amount), [10000, -2000]);
      expect(list.skip(2).map((e) => e.amount).toSet(), {
        5000.0,
        -3000.0,
        -1200.0,
      });
      expect(list.first.what, 'Got for sale');
      expect(list.first.date.month, lastMonth.month);
      expect(
        list.where((e) => e.source == CashSource.tapper).single.what,
        'Wages',
      );
      // Unpaid sale money is not cash yet.
      expect(list.fold<double>(0, (t, e) => t + e.amount), 8800);
    });

    test('opening carries the start balance and earlier months', () {
      seed();
      cash.setStartBalance(1000);
      expect(cash.firstMonth(now), lastMonth);
      expect(cash.openingFor(lastMonth), 1000);
      expect(cash.closingFor(lastMonth), 1000 + 10000 - 2000);
      expect(cash.openingFor(thisMonth), 9000);
      expect(cash.closingFor(thisMonth), 9000 + 5000 - 3000 - 1200);
    });

    test('start balance is saved, and must not be negative', () {
      cash.setStartBalance(2500);
      final saved = jsonDecode(jsonEncode(cash.exportState())) as Map;
      cash.clearAll();
      expect(cash.startBalance, 0);
      cash.importState(Map<String, dynamic>.from(saved));
      expect(cash.startBalance, 2500);
      expect(() => cash.setStartBalance(-1), throwsStateError);
    });

    test('balance before a day counts everything earlier', () {
      seed();
      cash.setStartBalance(500);
      expect(
        cash.balanceBefore(DateTime(lastMonth.year, lastMonth.month, 11)),
        500 + 10000,
      );
      expect(cash.balanceBefore(thisMonth), cash.openingFor(thisMonth));
    });

    test('Khata PDF adds the cashbook on a page of its own', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      seed();
      int pages(List<int> bytes) =>
          RegExp(r'/Type\s*/Page[^s]').allMatches(latin1.decode(bytes)).length;

      final withCash = await buildKhataReport(from: lastMonth, to: now);
      final without = await buildKhataReport(
        from: lastMonth,
        to: now,
        cashbook: false,
      );
      final cashOnly = await buildKhataReport(
        from: lastMonth,
        to: now,
        summary: false,
        sales: false,
        purchases: false,
        expenses: false,
      );
      expect(pages(withCash), pages(without) + 1);
      expect(pages(cashOnly), 1);
    });

    test('with nothing recorded, the cashbook starts this month', () {
      expect(cash.firstMonth(now), thisMonth);
      expect(cash.openingFor(thisMonth), 0);
    });
  });

  group('Cashbook tab', () {
    testWidgets('shows opening, closing and the calendar day', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      seed();
      await tester.pumpWidget(const MaterialApp(home: KhataPage()));
      await tester.tap(find.text('Cashbook'));
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const Key('cash-opening')),
          matching: find.text(formatRupees(8000)),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(
          of: find.byKey(const Key('cash-closing')),
          matching: find.text(formatRupees(8800)),
        ),
        findsOneWidget,
      );

      // Calendar opens on the latest day with money: day 1, net +₹800.
      expect(find.byKey(const Key('cash-day-net')), findsOneWidget);
      expect(find.text('Net +${formatRupees(800)}'), findsOneWidget);
      expect(find.text('TAP-0001'), findsOneWidget);

      // A day with nothing.
      await tester.tap(find.byKey(const Key('cash-day-2')));
      await tester.pumpAndSettle();
      expect(find.text('No money in or out on this day.'), findsOneWidget);

      // List shows the whole month.
      await tester.tap(find.text('List'));
      await tester.pumpAndSettle();
      expect(find.text('3 entries'), findsOneWidget);
    });

    testWidgets('the first month opening can be set', (tester) async {
      tester.view.physicalSize = const Size(1080, 2400);
      tester.view.devicePixelRatio = 2.6;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(const MaterialApp(home: KhataPage()));
      await tester.tap(find.text('Cashbook'));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('cash-opening')));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.descendant(
          of: find.byKey(const Key('cash-opening-amount')),
          matching: find.byType(TextField),
        ),
        '4500',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();

      expect(cash.startBalance, 4500);
      expect(
        find.descendant(
          of: find.byKey(const Key('cash-closing')),
          matching: find.text(formatRupees(4500)),
        ),
        findsOneWidget,
      );
    });
  });
}
