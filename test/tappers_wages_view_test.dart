import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/tapper.dart';
import 'package:rubberlink_flutter/screens/grower/my_tappers_page.dart';
import 'package:rubberlink_flutter/screens/grower/parties_page.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';
import 'package:rubberlink_flutter/services/tapper_service.dart';

void main() {
  final tappers = TapperService.instance;
  setUp(() {
    tappers.clearAll();
    SalesService.instance.clearAll();
    PurchaseService.instance.clearAll();
  });

  testWidgets('Parties lists buyers and sellers, not tappers', (tester) async {
    tappers.addTapper(name: 'Hidden Tapper');
    SalesService.instance.recordOutsideSale(
      buyer: 'Shown Buyer',
      productType: 'RSS 4',
      kg: 10,
      rate: 100,
      paidNow: 1000,
    );
    PurchaseService.instance.recordPurchase(
      seller: 'Owed Seller',
      productType: 'RSS 4',
      kg: 10,
      rate: 100,
      addToStock: false,
    );
    await tester.pumpWidget(const MaterialApp(home: PartiesPage()));
    await tester.pumpAndSettle();

    // Buyers first; paid in full, so Settled on the right.
    expect(find.text("You'll get"), findsOneWidget);
    expect(find.text("You'll give"), findsOneWidget);
    expect(find.text('Shown Buyer'), findsOneWidget);
    expect(find.text('Settled'), findsOneWidget);
    expect(find.text('Hidden Tapper'), findsNothing);
    expect(find.text('Owed Seller'), findsNothing);

    // Sellers side: what you owe, no counts on the switch.
    await tester.tap(find.text('Sellers'));
    await tester.pumpAndSettle();
    expect(find.text('Owed Seller'), findsOneWidget);
    expect(find.text('Shown Buyer'), findsNothing);
    expect(find.textContaining('Sellers '), findsNothing);
  });

  testWidgets('My Tappers opens on Wages: payments only, then pay', (
    tester,
  ) async {
    final a = tappers.addTapper(name: 'Paid Tapper');
    tappers.pay(a.id, amount: 2000, method: 'Cash');
    tappers.addTapper(name: 'New Tapper');

    await tester.pumpWidget(const MaterialApp(home: MyTappersPage()));
    await tester.pumpAndSettle();

    // Wages is first: paid this month, no amounts owed, no + Register.
    expect(find.textContaining('Paid in '), findsOneWidget);
    expect(find.textContaining('₹2,000 in '), findsOneWidget);
    expect(find.text('No payments yet'), findsOneWidget);
    expect(find.textContaining('owe'), findsNothing);
    expect(find.byType(FloatingActionButton), findsNothing);

    // Tap a tapper: their payments, then Pay with Wages / Advance / Bonus.
    await tester.tap(find.text('Paid Tapper'));
    await tester.pumpAndSettle();
    expect(find.text('Payments'), findsOneWidget);
    expect(find.text('Wages · Cash'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Pay'));
    await tester.pumpAndSettle();
    expect(find.text('Bonus'), findsOneWidget);
    expect(find.text('Bank transfer'), findsNothing);
    await tester.tap(find.text('Bonus'));
    await tester.enterText(find.byType(TextField), '300');
    await tester.tap(find.text('Save payment'));
    await tester.pumpAndSettle();
    expect(tappers.lastPayment(a.id)!.kind, TapperEntryKind.bonus);
    expect(find.text('Bonus · Cash'), findsOneWidget);
  });

  testWidgets('Register side, Left filter and the + Register button', (
    tester,
  ) async {
    tappers.addTapper(name: 'Working Tapper');
    final gone = tappers.addTapper(name: 'Gone Tapper');
    tappers.markLeft(gone.id, on: DateTime.now());

    await tester.pumpWidget(const MaterialApp(home: MyTappersPage()));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Register'));
    await tester.pumpAndSettle();
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(find.text('Working Tapper'), findsOneWidget);
    expect(find.text('Gone Tapper'), findsNothing);

    // The "left" box is a button: it shows who left.
    await tester.tap(find.byKey(const Key('stat-left')));
    await tester.pumpAndSettle();
    expect(find.text('Gone Tapper'), findsOneWidget);
    expect(find.text('Working Tapper'), findsNothing);

    // Record page has the Edit button.
    await tester.tap(find.text('Gone Tapper'));
    await tester.pumpAndSettle();
    expect(find.widgetWithText(OutlinedButton, 'Edit'), findsOneWidget);
  });
}
