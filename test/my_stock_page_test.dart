import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/screens/grower/my_stock_page.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';

void main() {
  final inventory = GrowerInventoryService.instance;

  StockEntry addLot(String productType, double kg, DateTime produced) {
    final stock = StockEntry(
      stockId: inventory.generateStockId(),
      lotNumber: inventory.generateLotNumber(),
      productType: productType,
      quantity: kg,
      productionDate: produced,
      dateRecorded: DateTime.now(),
    );
    inventory.addStockEntry(stock);
    return stock;
  }

  String list(StockEntry lot, double kg) {
    final id = inventory.generateListingId();
    inventory.addListing(
      SellListing(
        listingId: id,
        stockId: lot.stockId,
        productType: lot.productType,
        listedQuantity: kg,
        askingPrice: 180,
        listedAt: DateTime.now(),
      ),
    );
    return id;
  }

  testWidgets('overview and the four filters', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);

    // LOT-0001: 300 kg, 100 sold, 80 listed  -> in stock, listed, partly sold
    final a = addLot('RSS 4', 300, DateTime(2026, 2, 5));
    inventory.completeListing(list(a, 100));
    list(a, 80);
    // LOT-0002: 150 kg untouched               -> in stock
    addLot('RSS 4', 150, DateTime(2026, 4, 2));
    // LOT-0003: 250 kg all sold                 -> sold out only
    final c = addLot('RSS 3', 250, DateTime(2026, 1, 28));
    inventory.completeListing(list(c, 250));

    await tester.pumpWidget(const MaterialApp(home: MyStockPage()));

    // The filter bar: one segment per filter, label with its count below.
    Finder seg(StockFilter f) => find.byKey(ValueKey('stockFilter-${f.name}'));
    String count(StockFilter f) {
      final texts = tester
          .widgetList<Text>(
            find.descendant(of: seg(f), matching: find.byType(Text)),
          )
          .map((t) => t.data ?? '')
          .toList();
      return texts.last;
    }

    // Overview: only RSS 4 (RSS 3 is sold out), with all three figures.
    expect(find.text('Stock Overview'), findsOneWidget);
    expect(find.text('RSS 3'), findsNothing);
    expect(find.text('Available'), findsWidgets); // card + filter bar
    expect(find.text('Partly sold'), findsWidgets);
    expect(find.text('270 kg'), findsWidgets); // 120 + 150 available
    expect(find.text('100 kg'), findsWidgets); // sold from LOT-0001

    // Filter counts.
    expect(count(StockFilter.inStock), '2');
    expect(count(StockFilter.listed), '1');
    expect(count(StockFilter.partlySold), '1');
    expect(count(StockFilter.soldOut), '1');
    expect(find.text('270 kg ready to sell'), findsOneWidget);

    await tester.ensureVisible(seg(StockFilter.partlySold));
    await tester.pumpAndSettle();
    await tester.tap(seg(StockFilter.partlySold));
    await tester.pump();
    expect(find.text('LOT-0001'), findsOneWidget);
    // One number per row: the sold kg. No sales count, no on-hand text.
    expect(find.text('100 kg'), findsWidgets);
    expect(find.textContaining('still on hand'), findsNothing);
    expect(find.textContaining('sale'), findsNothing);

    await tester.ensureVisible(seg(StockFilter.soldOut));
    await tester.pumpAndSettle();
    await tester.tap(seg(StockFilter.soldOut));
    await tester.pump();
    expect(find.text('LOT-0003'), findsOneWidget);
    expect(find.text('LOT-0001'), findsNothing);

    // Tapping a product type filters the counts; Show all clears it.
    await tester.ensureVisible(seg(StockFilter.inStock));
    await tester.pumpAndSettle();
    await tester.tap(seg(StockFilter.inStock));
    await tester.pump();
    await tester.ensureVisible(find.text('RSS 4'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('RSS 4'));
    await tester.pump();
    expect(find.text('Show all'), findsOneWidget);
    expect(count(StockFilter.soldOut), '0');
    await tester.ensureVisible(find.text('Show all'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Show all'));
    await tester.pump();
    expect(count(StockFilter.soldOut), '1');
  });
}
