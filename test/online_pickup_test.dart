import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/screens/market/online_deal_page.dart';
import 'package:rubberlink_flutter/services/account_service.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/services/market_service.dart';
import 'package:rubberlink_flutter/services/online_deals.dart';
import 'package:rubberlink_flutter/services/online_listings.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';

import 'memory_deals.dart';

/// Pickup, weighing, payment and rating between two real people. One test
/// plays both phones; each phone's "already in Khata" record is swapped
/// when the side changes, as two phones would each have their own.
void main() {
  const jirania = ['Tripura', 'West Tripura', 'Jirania', 'Jirania'];
  const mohanpur = ['Tripura', 'West Tripura', 'Mohanpur', 'Hezamara'];
  final accounts = AccountService.instance;
  final market = MarketService.instance;
  final inv = GrowerInventoryService.instance;
  final sales = SalesService.instance;
  final purchases = PurchaseService.instance;
  const grower = Account(
    phone: '9000000001',
    role: UserRole.grower,
    name: 'Bimal Debbarma',
    place: jirania,
  );
  const dealer = Account(
    phone: '9000000002',
    role: UserRole.dealer,
    name: 'Ratan Das',
    place: mohanpur,
  );
  late MemoryDeals server;

  // Each phone's own record of what's already in its Khata.
  var growerBooks = (<String, String>{}, <String>{});
  var dealerBooks = (<String, String>{}, <String>{});

  void useBooks((Map<String, String>, Set<String>) b) {
    market.onlineBooked
      ..clear()
      ..addAll(b.$1);
    market.onlinePaid
      ..clear()
      ..addAll(b.$2);
  }

  (Map<String, String>, Set<String>) saveBooks() =>
      (Map.of(market.onlineBooked), Set.of(market.onlinePaid));

  var side = '';
  void asGrower() {
    if (side == 'dealer') dealerBooks = saveBooks();
    if (side != 'grower') useBooks(growerBooks);
    side = 'grower';
    server.uid = 'growerUid';
    accounts.useAccount(grower);
  }

  void asDealer() {
    if (side == 'grower') growerBooks = saveBooks();
    if (side != 'dealer') useBooks(dealerBooks);
    side = 'dealer';
    server.uid = 'dealerUid';
    accounts.useAccount(dealer);
  }

  /// The grower's lot and listing, and how it looks online.
  OnlineListing listed(double stockKg, double listKg, double price) {
    final s = StockEntry(
      stockId: inv.generateStockId(),
      lotNumber: inv.generateLotNumber(),
      productType: 'RSS 4',
      quantity: stockKg,
      productionDate: DateTime(2026, 10, 1),
      dateRecorded: DateTime.now(),
    );
    inv.addStockEntry(s);
    final id = inv.generateListingId();
    inv.addListing(
      SellListing(
        listingId: id,
        stockId: s.stockId,
        productType: 'RSS 4',
        listedQuantity: listKg,
        askingPrice: price,
        listedAt: DateTime.now(),
      ),
    );
    return OnlineListing(
      id: 'growerUid_$id',
      ownerUid: 'growerUid',
      sellerRole: 'grower',
      listingNumber: 'LST-0001',
      productType: 'RSS 4',
      kg: listKg,
      price: price,
      place: jirania,
      until: DateTime.now().add(const Duration(days: 5)),
      delivery: 'Buyer picks up',
      payment: 'Full payment on pickup',
    );
  }

  final tomorrow = DateTime.now().add(const Duration(days: 1));

  /// Offer and deal made (the grower takes the first offer).
  Future<String> made(OnlineListing l, double kg, double price) async {
    asDealer();
    final id = await server.makeOffer(
      l,
      price: price,
      kg: kg,
      pickup: tomorrow,
    );
    asGrower();
    await server.accept(id);
    asDealer();
    await server.share(id);
    return id;
  }

  setUp(() {
    server = MemoryDeals();
    OnlineDeals.current = server;
    side = '';
    growerBooks = (<String, String>{}, <String>{});
    dealerBooks = (<String, String>{}, <String>{});
    market.clearAll();
    inv.clearAll();
    sales.clearAll();
    purchases.clearAll();
  });
  tearDown(() {
    OnlineDeals.current = NoOnlineDeals();
    accounts.clearAll();
  });

  test('weigh less, grower agrees: sale and purchase at the weighed kg; '
      'paid in both books; both rate', () async {
    final l = listed(500, 400, 195);
    final id = await made(l, 400, 192);

    asDealer();
    expect(server.myTurn(server.byId(id)!), 'Weigh at pickup');
    expect(
      () => server.weigh(id, 390),
      throwsStateError, // less needs a reason
    );
    await server.weigh(id, 390, reason: 'Moisture');
    expect(server.byId(id)!.status, OnlineDealStatus.weighing);

    asGrower();
    expect(server.myTurn(server.byId(id)!), 'Check the weight');
    await server.agreeWeight(id);
    var d = server.byId(id)!;
    expect(d.status, OnlineDealStatus.pickedUp);
    expect(d.finalKg, 390);
    // The grower's Khata: a sale to the dealer, by name.
    final sale = sales.sales.single;
    expect(sale.kg, 390);
    expect(sale.rate, 192);
    expect(sale.buyer, 'Ratan Das');
    expect(server.bookedAs(id), sale.id);
    expect(
      inv.listings.where((x) => x.status == ListingStatus.active),
      isEmpty, // all 400 kg sold: nothing left listed
    );

    // The dealer's phone books the purchase and My Stock.
    asDealer();
    server.syncBooks();
    final p = purchases.purchases.single;
    expect(p.kg, 390);
    expect(p.seller, 'Bimal Debbarma');
    expect(server.myTurn(server.byId(id)!), 'Pay the seller');
    await server.markPaid(id, 'UPI', ref: '4521');
    expect(server.byId(id)!.paidAmount, 390 * 192);

    asGrower();
    expect(server.myTurn(server.byId(id)!), 'Check the payment');
    await server.notReceived(id);
    expect(server.byId(id)!.status, OnlineDealStatus.pickedUp);
    asDealer();
    await server.markPaid(id, 'UPI');
    asGrower();
    await server.gotPayment(id);
    expect(sales.sales.single.due, lessThan(0.01));
    server.syncBooks(); // only once
    expect(sales.sales.single.payments.length, 1);

    asDealer();
    server.syncBooks();
    expect(purchases.purchases.single.owed, lessThan(0.01));

    // Both rate, once each.
    expect(server.myTurn(server.byId(id)!), 'Rate the deal');
    await server.rate(id, 5, ['Weight as said']);
    expect(() => server.rate(id, 4, []), throwsStateError);
    expect(server.myTurn(server.byId(id)!), isNull);
    asGrower();
    await server.rate(id, 4, ['Paid on time']);
    d = server.byId(id)!;
    expect(d.ratingByBuyer!.stars, 5);
    expect(d.ratingBySeller!.stars, 4);
    expect(server.statusLine(d), 'Done');
  });

  test('part order: the rest stays listed, and a second dealer deal sells '
      'from it', () async {
    final l = listed(500, 400, 195);
    final first = await made(l, 150, 193);
    asDealer();
    await server.weigh(first, 150);
    asGrower();
    await server.agreeWeight(first);
    final left = inv.listings
        .where((x) => x.status == ListingStatus.active)
        .single;
    expect(left.listedQuantity, 250);
    expect(left.askingPrice, 195);

    // Another offer made on the old listing still sells, from what's left.
    final second = await made(l, 200, 194);
    asDealer();
    await server.weigh(second, 200);
    asGrower();
    await server.agreeWeight(second);
    expect(sales.sales.length, 2);
    expect(
      inv.listings
          .where((x) => x.status == ListingStatus.active)
          .single
          .listedQuantity,
      50,
    );
  });

  test(
    'grower gives their own weight; a closed listing stops the pickup',
    () async {
      final l = listed(500, 300, 195);
      final id = await made(l, 300, 192);
      asDealer();
      await server.weigh(id, 280, reason: 'Moisture');
      asGrower();
      expect(
        () => server.agreeWeight(id, ownKg: 301),
        throwsStateError, // more than agreed
      );
      await server.agreeWeight(id, ownKg: 295);
      expect(server.byId(id)!.finalKg, 295);
      expect(sales.sales.single.kg, 295);

      // Another deal, but the grower closes the listing in My Listings.
      final l2 = listed(300, 200, 195);
      final id2 = await made(l2, 200, 192);
      inv.cancelListing(l2.id.substring('growerUid_'.length));
      asDealer();
      await server.weigh(id2, 200);
      asGrower();
      expect(() => server.agreeWeight(id2), throwsStateError);
      expect(server.byId(id2)!.status, OnlineDealStatus.weighing);
    },
  );

  test('no-show: one more day; no cancelling after pickup', () async {
    final l = listed(500, 400, 195);
    asDealer();
    final id = await server.makeOffer(
      l,
      price: 192,
      kg: 100,
      pickup: DateTime.now(),
    );
    asGrower();
    await server.accept(id);
    expect(() => server.oneMoreDay(id), throwsStateError); // not late yet
    // Two days later the buyer still hasn't come.
    server.docs[id]!['pickup'] = DateTime.now().subtract(
      const Duration(days: 2),
    );
    expect(server.isNoShow(server.byId(id)!), isTrue);
    expect(server.statusLine(server.byId(id)!), endsWith('buyer didn’t come'));
    await server.oneMoreDay(id);
    expect(server.isNoShow(server.byId(id)!), isFalse);

    asDealer();
    await server.weigh(id, 100);
    asGrower();
    await server.agreeWeight(id);
    expect(() => server.cancel(id, 'Other'), throwsStateError);
  });

  testWidgets('deal page: grower checks the weight; Khata line shows', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    final l = listed(500, 400, 195);
    final id = await made(l, 400, 192);
    asDealer();
    await server.weigh(id, 396, reason: 'Moisture');
    asGrower();

    await tester.pumpWidget(MaterialApp(home: OnlineDealPage(dealId: id)));
    await tester.pumpAndSettle();
    expect(find.text('Check the weight'), findsOneWidget);
    expect(find.text('396 kg · Moisture'), findsOneWidget);
    expect(find.text('Cancel deal'), findsNothing); // picked up soon
    await tester.tap(find.byKey(const Key('deal-online-agree-weight')));
    await tester.pumpAndSettle();
    expect(find.text('In your Khata sales.'), findsOneWidget);
    expect(find.textContaining('Picked up · waiting'), findsWidgets);
  });
}
