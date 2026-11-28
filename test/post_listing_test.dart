import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/screens/grower/sell_page.dart';
import 'package:rubberlink_flutter/screens/grower/stock_detail_page.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/widgets/sheet_widgets.dart';

void main() {
  final inventory = GrowerInventoryService.instance;

  StockEntry addLot(String productType, double kg, DateTime made) {
    final s = StockEntry(
      stockId: inventory.generateStockId(),
      lotNumber: inventory.generateLotNumber(),
      productType: productType,
      quantity: kg,
      productionDate: made,
      dateRecorded: DateTime.now(),
    );
    inventory.addStockEntry(s);
    return s;
  }

  void phone(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);
  }

  test('one listing from several lots; sold and cancelled update lots', () {
    final a = addLot('RSS 3', 100, DateTime(2026, 1, 1));
    final b = addLot('RSS 3', 50, DateTime(2026, 2, 1));
    final terms = ListingTerms.standard(DateTime.now());

    final first = inventory.addLotListing(
      productType: 'RSS 3',
      quantities: {a.stockId: 100, b.stockId: 20},
      price: 300,
      terms: terms,
    );
    expect(first.listingNumber, startsWith('LST-'));
    expect(first.listedQuantity, 120);
    expect(first.allocations, hasLength(2));
    expect(inventory.availableQuantityForStock(a.stockId), 0);
    expect(inventory.availableQuantityForStock(b.stockId), 30);

    // Too much from a lot, wrong product type, or no price are refused.
    expect(
      () => inventory.addLotListing(
        productType: 'RSS 3',
        quantities: {b.stockId: 31},
        price: 300,
        terms: terms,
      ),
      throwsStateError,
    );
    expect(
      () => inventory.addLotListing(
        productType: 'RSS 4',
        quantities: {b.stockId: 10},
        price: 300,
        terms: terms,
      ),
      throwsStateError,
    );
    expect(
      () => inventory.addLotListing(
        productType: 'RSS 3',
        quantities: {b.stockId: 10},
        price: 0,
        terms: terms,
      ),
      throwsStateError,
    );

    final second = inventory.addLotListing(
      productType: 'RSS 3',
      quantities: {b.stockId: 30},
      price: 305,
      terms: terms,
    );
    expect(second.listingNumber, isNot(first.listingNumber));

    inventory.completeListing(first.listingId);
    expect(inventory.stockById(a.stockId)!.soldQuantity, 100);
    expect(inventory.stockById(b.stockId)!.soldQuantity, 20);

    inventory.cancelListing(second.listingId);
    expect(inventory.listingById(second.listingId)!.cancelledAt, isNotNull);
    expect(inventory.availableQuantityForStock(b.stockId), 30);
  });

  test('listings past their "available until" expire and free their kg', () {
    final lot = addLot('ISNR 20', 70, DateTime(2026, 5, 1));
    final now = DateTime.now();
    final listing = inventory.addLotListing(
      productType: 'ISNR 20',
      quantities: {lot.stockId: 50},
      price: 280,
      terms: ListingTerms.standard(now).copyWith(
        availableFrom: now.subtract(const Duration(days: 3)),
        availableUntil: now.add(const Duration(hours: 1)),
      ),
    );
    expect(inventory.availableQuantityForStock(lot.stockId), 20);

    expect(inventory.expireOverdue(now), 0);
    expect(inventory.expireOverdue(now.add(const Duration(hours: 2))), 1);
    expect(
      inventory.listingById(listing.listingId)!.status,
      ListingStatus.expired,
    );
    expect(inventory.availableQuantityForStock(lot.stockId), 70);
  });

  testWidgets('Post Listing: product type, lots, kg and price, terms', (
    tester,
  ) async {
    phone(tester);
    addLot('Non-graded Sheet', 80, DateTime(2026, 3, 1));
    addLot('Non-graded Sheet', 60, DateTime(2026, 3, 5));

    await tester.pumpWidget(const MaterialApp(home: SellPage()));
    await tester.tap(find.text('Post Listing'));
    await tester.pumpAndSettle();

    // Step 1: product type.
    expect(
      find.text('Which product type do you want to sell?'),
      findsOneWidget,
    );
    await tester.tap(find.text('Next'));
    await tester.pump();
    expect(find.text('Pick a product type.'), findsOneWidget);
    await tester.tap(find.text('Non-graded Sheet'));
    await tester.pump();
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 2: tick both lots.
    expect(find.text('Which lots?'), findsOneWidget);
    await tester.tap(find.text('Select all'));
    await tester.pump();
    expect(find.text('2 lots selected · 140 kg'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 3: lower one lot, set a price.
    expect(find.text('How much from each lot?'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(1), '40');
    await tester.enterText(
      find.widgetWithText(
        SheetTextField,
        'Price for the whole listing (₹ per kg)',
      ),
      '200',
    );
    await tester.pump();
    expect(find.text('₹24,000'), findsOneWidget); // 120 kg × ₹200
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 4: terms.
    expect(find.text('Listing terms'), findsOneWidget);
    await tester.tap(find.text('Next'));
    await tester.pumpAndSettle();

    // Step 5: review; Edit price comes back here, then post.
    expect(find.text('Review listing'), findsOneWidget);
    expect(find.text('Non-graded Sheet · 120 kg'), findsOneWidget);
    await tester.tap(find.text('Edit').at(1));
    await tester.pumpAndSettle();
    expect(find.text('How much from each lot?'), findsOneWidget);
    await tester.tap(find.text('Back to review'));
    await tester.pumpAndSettle();
    expect(find.text('Review listing'), findsOneWidget);
    await tester.tap(find.text('Post Listing').last);
    await tester.pumpAndSettle();

    final posted = inventory.listings.last;
    expect(posted.productType, 'Non-graded Sheet');
    expect(posted.listedQuantity, 120);
    expect(posted.terms, isNotNull);
    expect(
      find.textContaining('${posted.listingNumber} posted'),
      findsOneWidget,
    );
    expect(find.text(posted.listingNumber), findsOneWidget); // row on Sell
  });

  testWidgets('Sell This Lot starts at step 3 with that lot', (tester) async {
    phone(tester);
    final lot = addLot('Field Scrap', 90, DateTime(2026, 4, 1));

    await tester.pumpWidget(
      MaterialApp(home: StockDetailPage(stockId: lot.stockId)),
    );
    await tester.tap(find.text('Sell This Lot'));
    await tester.pumpAndSettle();

    expect(find.text('How much from each lot?'), findsOneWidget);
    expect(find.text(lot.lotNumber), findsWidgets);
    expect(find.text('‹ Back'), findsNothing);
  });
}
