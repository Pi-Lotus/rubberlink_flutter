import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/core/formatters.dart';
import 'package:rubberlink_flutter/screens/grower/parties_page.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';

void main() {
  setUp(() {
    SalesService.instance.clearAll();
    PurchaseService.instance.clearAll();
  });

  testWidgets('buyer page: number, amount still due with date, or Paid', (
    tester,
  ) async {
    final sales = SalesService.instance;
    final paid = sales.recordOutsideSale(
      buyer: 'Page Buyer',
      productType: 'RSS 4',
      kg: 10,
      rate: 100,
      paidNow: 1000,
    );
    final open = sales.recordOutsideSale(
      buyer: 'Page Buyer',
      productType: 'RSS 4',
      kg: 20,
      rate: 100,
      dueInDays: 7,
    );

    await tester.pumpWidget(
      const MaterialApp(
        home: PartyPage(name: 'Page Buyer', kind: PartyKind.buyer),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text(paid.saleNumber), findsOneWidget);
    expect(find.text('Paid'), findsOneWidget);
    expect(find.text(open.saleNumber), findsOneWidget);
    expect(find.text('Due ${formatShortDate(open.dueDate)}'), findsOneWidget);
    // No product or kg on the rows any more.
    expect(find.textContaining('RSS 4'), findsNothing);
  });

  testWidgets('seller page: Owe by date', (tester) async {
    final p = PurchaseService.instance.recordPurchase(
      seller: 'Page Seller',
      productType: 'RSS 4',
      kg: 10,
      rate: 100,
      dueInDays: 5,
      addToStock: false,
    );
    await tester.pumpWidget(
      const MaterialApp(
        home: PartyPage(name: 'Page Seller', kind: PartyKind.seller),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text(p.purchaseNumber), findsOneWidget);
    expect(find.text('Owe by ${formatShortDate(p.dueDate)}'), findsOneWidget);
  });
}
