import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/widgets/sheet_widgets.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/screens/grower/add_stock_sheet.dart';
import 'package:rubberlink_flutter/screens/grower/stock_detail_page.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';

void main() {
  final inventory = GrowerInventoryService.instance;

  void phoneScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.8125;
    tester.view.padding = const FakeViewPadding(top: 100, bottom: 135);
    tester.view.viewPadding = const FakeViewPadding(top: 100, bottom: 135);
    addTearDown(tester.view.reset);
  }

  testWidgets('every product type shows the same short form', (tester) async {
    phoneScreen(tester);
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () => showAddStockSheet(context),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    for (final productType in ['RSS 4', 'Field Scrap']) {
      await tester.tap(find.text(productType));
      await tester.pumpAndSettle();

      // Only Quantity and Remarks are typed; no sheets, DRC or storage.
      expect(find.byType(SheetTextField), findsNWidgets(2));
      // No date field: lots are dated when saved.
      expect(find.text('Produced on'), findsNothing);
      expect(
        find.text('The lot is dated today when you save it.'),
        findsOneWidget,
      );
      expect(find.text('Source'), findsOneWidget);
      expect(find.textContaining('Sheets'), findsNothing);
      expect(find.textContaining('DRC'), findsNothing);
      expect(find.textContaining('Storage'), findsNothing);
    }

    // Short enough that Save is on screen without scrolling.
    final save = tester.getRect(find.text('Save Stock'));
    expect(save.bottom, lessThan(2340 / 2.8125 - 135 / 2.8125));
  });

  testWidgets('Adjust Qty previews the new weight and saves', (tester) async {
    phoneScreen(tester);

    final stock = StockEntry(
      stockId: inventory.generateStockId(),
      lotNumber: inventory.generateLotNumber(),
      productType: 'RSS 4',
      quantity: 500,
      productionDate: DateTime(2026, 3, 5),
      dateRecorded: DateTime.now(),
    );
    inventory.addStockEntry(stock);
    // 450 kg listed leaves only 50 kg that can be removed.
    inventory.addListing(
      SellListing(
        listingId: inventory.generateListingId(),
        stockId: stock.stockId,
        productType: 'RSS 4',
        listedQuantity: 450,
        askingPrice: 180,
        listedAt: DateTime.now(),
      ),
    );

    await tester.pumpWidget(
      MaterialApp(home: StockDetailPage(stockId: stock.stockId)),
    );
    await tester.tap(find.text('Adjust Qty'));
    await tester.pumpAndSettle();

    expect(find.text('RSS 4 · current weight 500 kg'), findsOneWidget);

    // Too much: red warning instead of a new weight.
    await tester.enterText(find.widgetWithText(SheetTextField, 'Amount'), '80');
    await tester.pump();
    expect(find.textContaining('Only 50 kg can be removed'), findsOneWidget);

    await tester.enterText(find.widgetWithText(SheetTextField, 'Amount'), '12');
    await tester.pump();
    expect(find.textContaining('488 kg', findRichText: true), findsOneWidget);

    // No reason box until "Other" is picked.
    expect(find.widgetWithText(SheetTextField, 'What happened?'), findsNothing);
    await tester.tap(find.text('Other'));
    await tester.pump();
    await tester.tap(find.text('Save Adjustment'));
    await tester.pumpAndSettle();
    expect(find.text('Describe what happened.'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(SheetTextField, 'What happened?'),
      'Rain damage',
    );
    await tester.tap(find.text('Save Adjustment'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(inventory.stockById(stock.stockId)!.currentQuantity, 488);
    expect(
      inventory.stockById(stock.stockId)!.adjustments.single.reason,
      'Other · Rain damage',
    );
    expect(find.text('Quantity adjusted'), findsOneWidget);
  });

  testWidgets('Add greys out Drying loss and Damaged', (tester) async {
    phoneScreen(tester);
    final stock = StockEntry(
      stockId: inventory.generateStockId(),
      lotNumber: inventory.generateLotNumber(),
      productType: 'RSS 5',
      quantity: 200,
      productionDate: DateTime(2026, 3, 1),
      dateRecorded: DateTime.now(),
    );
    inventory.addStockEntry(stock);

    await tester.pumpWidget(
      MaterialApp(home: StockDetailPage(stockId: stock.stockId)),
    );
    await tester.tap(find.text('Adjust Qty'));
    await tester.pumpAndSettle();

    // Drying loss is the default; switching to Add moves it to Reweighed.
    await tester.tap(find.text('Add'));
    await tester.pump();
    expect(
      find.text('Drying loss and Damaged can only reduce a lot.'),
      findsOneWidget,
    );
    await tester.tap(find.text('Damaged')); // greyed out: ignored
    await tester.pump();

    await tester.enterText(find.widgetWithText(SheetTextField, 'Amount'), '5');
    await tester.tap(find.text('Save Adjustment'));
    await tester.pumpAndSettle();

    final saved = inventory.stockById(stock.stockId)!.adjustments.single;
    expect(saved.reason, 'Reweighed');
    expect(saved.amount, 5);
  });

  test('the service refuses an added drying loss', () {
    final stock = StockEntry(
      stockId: inventory.generateStockId(),
      lotNumber: inventory.generateLotNumber(),
      productType: 'RSS 3',
      quantity: 100,
      productionDate: DateTime(2026, 3, 1),
      dateRecorded: DateTime.now(),
    );
    inventory.addStockEntry(stock);
    expect(
      () => inventory.adjustStock(stock.stockId, 5, 'Drying loss'),
      throwsStateError,
    );
    inventory.adjustStock(stock.stockId, -5, 'Drying loss');
    expect(inventory.stockById(stock.stockId)!.currentQuantity, 95);
  });
}
