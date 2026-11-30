import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/market.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/screens/market/deal_page.dart';
import 'package:rubberlink_flutter/screens/market/dealer_market_page.dart';
import 'package:rubberlink_flutter/screens/market/market_page.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/services/market_service.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';

void main() {
  final market = MarketService.instance;
  final inv = GrowerInventoryService.instance;
  final sales = SalesService.instance;
  final purchases = PurchaseService.instance;

  setUp(() {
    market.clearAll();
    inv.clearAll();
    sales.clearAll();
    purchases.clearAll();
  });

  StockEntry lot(String grade, double kg) {
    final s = StockEntry(
      stockId: inv.generateStockId(),
      lotNumber: inv.generateLotNumber(),
      productType: grade,
      quantity: kg,
      productionDate: DateTime(2026, 10, 1),
      dateRecorded: DateTime.now(),
    );
    inv.addStockEntry(s);
    return s;
  }

  String listing(StockEntry s, double kg, double price) {
    final id = inv.generateListingId();
    inv.addListing(
      SellListing(
        listingId: id,
        stockId: s.stockId,
        productType: s.productType,
        listedQuantity: kg,
        askingPrice: price,
        listedAt: DateTime.now(),
      ),
    );
    return id;
  }

  group('selling', () {
    test('offer, counter, confirm, weigh, pay, rate', () {
      final s = lot('RSS 4', 500);
      listing(s, 420, 290);
      expect(market.receiveSampleOffers(), 1);
      expect(market.receiveSampleOffers(), 0); // only once per listing

      final d = market.dealsFor(MarketSide.selling).single;
      expect(d.status, DealStatus.offered);
      expect(d.price, 288);
      expect(d.kg, 420);
      expect(d.otherShown, 'Buyer 1'); // name hidden before the deal

      market.counter(d.id, 291); // within ₹3: the buyer takes it
      expect(d.status, DealStatus.agreed);
      market.confirm(d.id); // grower confirms last
      expect(d.status, DealStatus.confirmed);
      expect(d.otherShown, 'Ratan Traders');

      market.buyerArrives(d.id);
      expect(d.status, DealStatus.weighing);
      expect(d.weighedKg, 412);
      market.agreeWeight(d.id);
      expect(d.status, DealStatus.pickedUp);
      final sale = sales.sales.single;
      expect(sale.kg, 412);
      expect(sale.rate, 291);
      expect(sale.buyer, 'Ratan Traders');
      expect(inv.availableQuantityForStock(s.stockId), 500 - 412);

      market.buyerPays(d.id);
      expect(d.status, DealStatus.paidMarked);
      market.gotPayment(d.id);
      expect(d.status, DealStatus.paid);
      expect(sales.sales.single.due, 0);
      expect(market.myTurn(d), 'Rate the deal');
      market.rate(d.id, 5, ['Paid on time']);
      expect(market.myTurn(d), isNull);
      expect(() => market.cancel(d.id, 'Other'), throwsStateError);
    });

    test('a high counter gets met halfway; accepting makes the deal', () {
      listing(lot('RSS 4', 500), 400, 290);
      market.receiveSampleOffers();
      final d = market.dealsFor(MarketSide.selling).single;
      market.counter(d.id, 300);
      expect(d.status, DealStatus.offered);
      expect(d.price, 294);
      expect(() => market.counter(d.id, 290), throwsStateError);
      market.acceptOffer(d.id);
      expect(d.status, DealStatus.confirmed);
    });

    test('every other offer is for part of the listing', () {
      final s = lot('RSS 4', 900);
      listing(s, 400, 290);
      listing(s, 300, 290);
      market.receiveSampleOffers();
      final kgs = market.dealsFor(MarketSide.selling).map((d) => d.kg).toSet();
      expect(kgs, {400.0, 150.0});
    });

    test('offering stock for a wanted post, then cancelling', () {
      final s = lot('RSS 5', 300);
      final w = MarketService.sampleWanted.firstWhere(
        (x) => x.productType == 'RSS 5',
      );
      final d = market.offerToWanted(
        w.id,
        stockId: s.stockId,
        kg: 200,
        price: market.wantedMaxPrice(w),
      );
      expect(d.status, DealStatus.agreed);
      expect(inv.availableQuantityForStock(s.stockId), 100); // held
      market.confirm(d.id);
      market.cancel(d.id, 'Truck problem');
      expect(d.status, DealStatus.cancelled);
      expect(inv.availableQuantityForStock(s.stockId), 300); // back
    });
  });

  group('buying', () {
    test('offer, counter, weigh, pay', () {
      final l = MarketService.sampleListings.first;
      final ask = market.samplePrice(l);
      final pickup = DateTime.now().add(const Duration(days: 2));
      final d = market.makeOffer(l.id, price: ask - 6, kg: 400, pickup: pickup);
      expect(d.status, DealStatus.countered);
      expect(d.price, ask - 3);
      market.acceptCounter(d.id);
      expect(d.status, DealStatus.confirmed);

      expect(() => market.weigh(d.id, 390), throwsStateError); // no reason
      expect(() => market.weigh(d.id, 410), throwsStateError); // too much
      market.weigh(d.id, 390, reason: 'Moisture');
      expect(d.status, DealStatus.pickedUp);
      final p = purchases.purchases.single;
      expect(p.kg, 390);
      expect(p.lotNumber, isNotNull); // into My Stock
      expect(market.sampleKgLeft(l), l.kg - 390);

      market.markPaid(d.id, p.amount, 'UPI', ref: '1234');
      expect(d.status, DealStatus.paid);
      expect(purchases.purchases.single.owed, 0);
    });

    test('an offer at the asking price is confirmed at once', () {
      final l = MarketService.sampleListings.first;
      final d = market.makeOffer(
        l.id,
        price: market.samplePrice(l),
        kg: 100,
        pickup: DateTime.now(),
      );
      expect(d.status, DealStatus.confirmed);
      expect(
        () => market.makeOffer(
          l.id,
          price: 100,
          kg: l.kg + 1,
          pickup: DateTime.now(),
        ),
        throwsStateError,
      );
    });

    test('wanted post gets answers; accepting makes a deal', () {
      final w = market.postWanted(
        productType: 'RSS 4',
        kg: 1000,
        maxPrice: 290,
        by: DateTime.now().add(const Duration(days: 5)),
      );
      expect(w.responses.map((r) => r.kg), [420, 300, 100]);
      final d = market.acceptResponse(w.id, 0);
      expect(d.status, DealStatus.confirmed);
      expect(w.responses.first.dealId, d.id);
      expect(() => market.acceptResponse(w.id, 0), throwsStateError);
    });
  });

  test('saved and loaded', () {
    listing(lot('RSS 4', 500), 420, 290);
    market.receiveSampleOffers();
    market.postWanted(
      productType: 'RSS 5',
      kg: 300,
      maxPrice: 285,
      by: DateTime.now(),
    );
    market.side = MarketSide.buying;
    final saved = jsonDecode(jsonEncode(market.exportState())) as Map;
    market.clearAll();
    market.importState(Map<String, dynamic>.from(saved));
    expect(market.side, MarketSide.buying);
    final d = market.dealsFor(MarketSide.selling).single;
    expect(d.messages, isNotEmpty);
    expect(d.messages.first.price, 288);
    expect(market.myWanted.single.responses.length, 3);
    expect(market.receiveSampleOffers(), 0);
  });

  testWidgets('Deal page: tap through a sale to the rating', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    listing(lot('RSS 4', 500), 420, 290);
    market.receiveSampleOffers();
    final id = market.dealsFor(MarketSide.selling).single.id;
    await tester.pumpWidget(MaterialApp(home: DealPage(dealId: id)));

    Future<void> tap(String key) async {
      await tester.scrollUntilVisible(find.byKey(Key(key)), 200);
      await tester.tap(find.byKey(Key(key)));
      await tester.pumpAndSettle();
    }

    await tap('deal-accept');
    expect(find.text('Ratan Traders'), findsOneWidget);
    await tap('deal-demo'); // buyer comes
    await tap('deal-agree-weight');
    expect(find.textContaining('S-0001 in Khata'), findsOneWidget);
    await tap('deal-demo'); // buyer pays
    await tap('deal-got-paid');
    await tap('deal-rate');
    await tester.tap(find.text('Done'));
    await tester.pumpAndSettle();
    expect(market.dealById(id)!.myStars, 5);
  });

  test('a dealer selling gets offers from factories, and factory posts', () {
    final s = lot('RSS 4', 2000);
    listing(s, 1240, 292);
    expect(market.receiveSampleOffers(toDealer: true), 1);
    final d = market.dealsFor(MarketSide.selling).single;
    expect(d.otherShown, 'Factory 1'); // name hidden until the deal
    market.acceptOffer(d.id);
    expect(d.otherShown, 'Tripura Rubber Works');

    final fw = MarketService.factoryWanted.first;
    expect(MarketService.buyerOf(fw).alias, 'Factory 1');
    final w = market.offerToWanted(
      fw.id,
      stockId: s.stockId,
      kg: 500,
      price: market.wantedMaxPrice(fw),
    );
    expect(w.status, DealStatus.agreed);
    expect(w.otherAlias, 'Factory 1');
  });

  testWidgets('Dealer Market: buying by default, switch to selling', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    listing(lot('RSS 4', 2000), 1240, 292);
    await tester.pumpWidget(const MaterialApp(home: DealerMarketPage()));
    await tester.pumpAndSettle();
    expect(find.text('For sale near you'), findsOneWidget);
    expect(find.text('Post what you want'), findsOneWidget);

    await tester.tap(find.text('I’m selling'));
    await tester.pumpAndSettle();
    expect(find.text('Factory 1 · RSS 4 · 1240 kg'), findsOneWidget);
    expect(find.text('Post listing'), findsOneWidget);
    await tester.scrollUntilVisible(find.text('Factories want'), 200);
    expect(find.text('Factories want'), findsOneWidget);
    await tester.scrollUntilVisible(
      find.byKey(const Key('dealer-margin')),
      200,
    );
    expect(find.byKey(const Key('dealer-margin')), findsOneWidget);
    expect(market.side, MarketSide.selling); // remembered
  });

  testWidgets('Market page: selling only, with offers and wanted posts', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    listing(lot('RSS 4', 500), 420, 290);
    await tester.pumpWidget(const MaterialApp(home: MarketPage()));
    await tester.pumpAndSettle();
    expect(find.text('Buyer 1 · RSS 4 · 420 kg'), findsOneWidget);
    expect(find.text('Answer the offer'), findsOneWidget);

    // Growers only sell: no buying side, and the button posts a listing.
    expect(find.text('I’m buying'), findsNothing);
    expect(find.text('For sale near you'), findsNothing);
    expect(find.text('Post listing'), findsOneWidget);
    expect(find.text('Buyers want'), findsOneWidget);
  });
}
