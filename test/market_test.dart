import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/market.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/screens/market/market_page.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/services/market_service.dart';

void main() {
  final market = MarketService.instance;
  final inv = GrowerInventoryService.instance;

  setUp(() {
    market.clearAll();
    inv.clearAll();
  });

  String listing(double kg, {bool held = false}) {
    final s = StockEntry(
      stockId: inv.generateStockId(),
      lotNumber: inv.generateLotNumber(),
      productType: 'RSS 4',
      quantity: kg,
      productionDate: DateTime(2026, 10, 1),
      dateRecorded: DateTime.now(),
    );
    inv.addStockEntry(s);
    final id = inv.generateListingId();
    final now = DateTime.now();
    inv.addListing(
      SellListing(
        listingId: id,
        stockId: s.stockId,
        productType: 'RSS 4',
        listedQuantity: kg,
        askingPrice: 290,
        listedAt: now,
        terms: held
            ? ListingTerms.standard(now)
                  .copyWith(visibility: ListingVisibility.chosenBuyers)
            : null,
      ),
    );
    return id;
  }

  test('saved and loaded; the old demo\'s deals are left behind', () {
    market.side = MarketSide.selling;
    market.onlineBooked['deal1'] = 'sale1';
    market.onlinePaid.add('deal1');
    market.onlineRelisted['RL-LST-1'] = 'RL-LST-2';
    final saved = jsonDecode(jsonEncode(market.exportState())) as Map;
    market.clearAll();
    market.importState({
      ...Map<String, dynamic>.from(saved),
      'deals': [
        {'id': 'deal9', 'status': 'offered'},
      ], // from the old demo
    });
    expect(market.side, MarketSide.selling);
    expect(market.onlineBooked, {'deal1': 'sale1'});
    expect(market.onlinePaid, {'deal1'});
    expect(market.onlineRelisted, {'RL-LST-1': 'RL-LST-2'});
    expect(market.exportState().containsKey('deals'), isFalse);
  });

  test('free stock leaves out what is listed or held', () {
    listing(300);
    listing(100, held: true);
    expect(market.availableKg('RSS 4'), 0);
  });

  testWidgets('grower Market: my listings, no demo, needs internet', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final open = listing(300);
    final held = listing(100, held: true);
    await tester.pumpWidget(const MaterialApp(home: MarketPage()));
    await tester.pumpAndSettle();
    expect(find.text('Offers and deals'), findsOneWidget);
    expect(find.textContaining('needs the internet'), findsOneWidget);
    expect(find.textContaining('Demo'), findsNothing);
    expect(
      find.descendant(
        of: find.byKey(Key('my-listing-$open')),
        matching: find.text('Online · no offers yet'),
      ),
      findsOneWidget,
    );
    expect(
      find.descendant(
        of: find.byKey(Key('my-listing-$held')),
        matching: find.text('Held for a dealer’s wanted post'),
      ),
      findsOneWidget,
    );
    await tester.scrollUntilVisible(find.text('Buyers want'), 200);
    expect(
      find.text('No dealer has posted what they want right now.'),
      findsOneWidget,
    );
  });
}
