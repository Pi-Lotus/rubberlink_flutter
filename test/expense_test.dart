import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/storage/codecs.dart';
import 'package:rubberlink_flutter/models/expense.dart';
import 'package:rubberlink_flutter/models/tapper.dart';
import 'package:rubberlink_flutter/screens/grower/add_expense_sheet.dart';
import 'package:rubberlink_flutter/services/expense_service.dart';
import 'package:rubberlink_flutter/services/tapper_service.dart';

void main() {
  final expenses = ExpenseService.instance;
  final tappers = TapperService.instance;
  setUp(() {
    expenses.clearAll();
    tappers.clearAll();
  });

  group('farm expenses', () {
    test('saved with name, amount, method and date, newest first', () {
      final a = expenses.add(
        name: 'Fertiliser',
        amount: 1200,
        method: 'Cash',
        date: DateTime(2026, 11, 3),
      );
      final b = expenses.add(name: 'acid', amount: 300, method: 'UPI');
      expect(b.name, 'Acid'); // matches the list's spelling
      expect(expenses.expenses.map((e) => e.id), [b.id, a.id]);
      expect(a.date, DateTime(2026, 11, 3));
    });

    test('a new name is remembered once, and saved', () {
      expenses.add(name: 'Raincoat', amount: 450, method: 'Cash');
      expenses.add(name: 'raincoat', amount: 450, method: 'Cash');
      expect(expenses.moreNames.where((n) => n == 'Raincoat').length, 1);

      final saved = jsonDecode(jsonEncode(expenses.exportState())) as Map;
      expenses.importState(Map<String, dynamic>.from(saved));
      expect(expenses.moreNames, contains('Raincoat'));
      expect(expenses.expenses.length, 2);
    });

    test('needs a name and an amount', () {
      expect(
        () => expenses.add(name: ' ', amount: 10, method: 'Cash'),
        throwsStateError,
      );
      expect(
        () => expenses.add(name: 'Tools', amount: 0, method: 'Cash'),
        throwsStateError,
      );
    });

    test('round trip through JSON', () {
      final e = Expense(
        id: 'E1',
        name: 'Tools',
        amount: 900,
        method: 'UPI',
        date: DateTime(2026, 11, 8),
      );
      final back = expenseFromJson(
        Map<String, dynamic>.from(
          jsonDecode(jsonEncode(expenseToJson(e))) as Map,
        ),
      );
      expect(back.name, 'Tools');
      expect(back.amount, 900);
      expect(back.method, 'UPI');
      expect(back.date, DateTime(2026, 11, 8));
    });

    test('expenses stay out of the tapper wages book', () {
      final t = tappers.addTapper(name: 'Book Tapper');
      expenses.add(name: 'Tools', amount: 900, method: 'Cash');
      expect(tappers.entriesFor(t.id), isEmpty);
      expect(tappers.paidInAll(t.id), 0);
    });
  });

  test('tapper payments: wages, advance and bonus are all recorded', () {
    final t = tappers.addTapper(name: 'Pay Tapper');
    final p = tappers.pay(t.id, amount: 2000, method: 'Cash');
    expect(p.kind, TapperEntryKind.paid);
    expect(p.name, 'Wages');
    final a = tappers.pay(
      t.id,
      amount: 1500,
      method: 'UPI',
      kind: TapperEntryKind.advance,
      date: DateTime(2026, 10, 3),
    );
    expect(a.name, 'Advance');
    final b = tappers.pay(
      t.id,
      amount: 200,
      method: 'Cash',
      kind: TapperEntryKind.bonus,
    );
    expect(b.name, 'Bonus');
    expect(tappers.paidInAll(t.id), 3700);
    expect(tappers.paidInMonth(t.id, DateTime.now()), 2200);
    expect(tappers.lastPayment(t.id)!.date.month, DateTime.now().month);
    expect(tappers.allPayments().length, 3);
    expect(TapperService.paymentMethods, ['Cash', 'UPI']);
  });

  testWidgets('Add expense: pick from the list, or type a new name', (
    tester,
  ) async {
    Expense? result;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (context) => TextButton(
              onPressed: () async {
                result = await showModalBottomSheet<Expense>(
                  context: context,
                  isScrollControlled: true,
                  builder: (_) => const AddExpenseSheet(),
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Used often'), findsNothing);

    // Open the list and pick Acid.
    await tester.tap(find.byIcon(Icons.keyboard_arrow_down));
    await tester.pumpAndSettle();
    expect(find.text('Used often'), findsOneWidget);
    expect(find.text('New expense name'), findsOneWidget);
    await tester.tap(find.text('Acid'));
    await tester.pumpAndSettle();
    expect(find.text('Used often'), findsNothing);

    // Type a new name and add it.
    await tester.enterText(find.byKey(const Key('expense-name')), 'Raincoat');
    await tester.pumpAndSettle();
    await tester.tap(find.text('Add "Raincoat" as new'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, '').last, '450');
    await tester.ensureVisible(find.text('Save expense'));
    await tester.tap(find.text('Save expense'));
    await tester.pumpAndSettle();

    expect(result?.name, 'Raincoat');
    expect(result?.amount, 450);
    expect(expenses.moreNames, contains('Raincoat'));
  });
}
