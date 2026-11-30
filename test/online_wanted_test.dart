import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/models/sell_listing.dart';
import 'package:rubberlink_flutter/models/stock_entry.dart';
import 'package:rubberlink_flutter/screens/market/market_page.dart';
import 'package:rubberlink_flutter/screens/market/online_deal_page.dart';
import 'package:rubberlink_flutter/services/account_service.dart';
import 'package:rubberlink_flutter/services/grower_inventory_service.dart';
import 'package:rubberlink_flutter/services/market_service.dart';
import 'package:rubberlink_flutter/services/online_deals.dart';
import 'package:rubberlink_flutter/services/online_wanted.dart';
import 'package:rubberlink_flutter/services/sales_service.dart';

import 'memory_deals.dart';

/// Wanted posts kept in memory; [uid] says who's using it.
class MemoryWanted extends OnlineWanted {
  final Map<String, Map<String, dynamic>> docs = {};
  String? uid;
  int _next = 0;

  @override
  bool get isOnline => true;

  @override
  String? get myUid => uid;

  @override
  List<OnlineWantedPost> get posts => [
    for (final e in docs.entries)
      if (e.value['status'] == 'open')
        ?OnlineWantedPost.fromMap(e.key, e.value),
  ];

  @override
  Future<String> create(Map<String, dynamic> data) async {
    final id = 'want${++_next}';
    docs[id] = {...data, 'createdAt': DateTime.now()};
    notifyListeners();
    return id;
  }

  @override
  Future<void> closePost(String id) async {
    docs[id]!['status'] = 'closed';
    notifyListeners();
  }
}

void main() {
  const jirania = ['Tripura', 'West Tripura', 'Jirania', 'Jirania'];
  const mohanpur = ['Tripura', 'West Tripura', 'Mohanpur', 'Hezamara'];
  final accounts = AccountService.instance;
  final inv = GrowerInventoryService.instance;
  final market = MarketService.instance;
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
  late MemoryDeals deals;
  late MemoryWanted wanted;

  void asGrower() {
    deals.uid = 'growerUid';
    wanted.uid = 'growerUid';
    accounts.useAccount(grower);
  }

  void asDealer() {
    deals.uid = 'dealerUid';
    wanted.uid = 'dealerUid';
    accounts.useAccount(dealer);
  }

  void stock(double kg) => inv.addStockEntry(
    StockEntry(
      stockId: inv.generateStockId(),
      lotNumber: inv.generateLotNumber(),
      productType: 'RSS 4',
      quantity: kg,
      productionDate: DateTime(2026, 10, 1),
      dateRecorded: DateTime.now(),
    ),
  );

  final tomorrow = DateTime.now().add(const Duration(days: 1));

  setUp(() {
    deals = MemoryDeals();
    wanted = MemoryWanted();
    OnlineDeals.current = deals;
    OnlineWanted.current = wanted;
    market.clearAll();
    inv.clearAll();
    SalesService.instance.clearAll();
  });
  tearDown(() {
    OnlineDeals.current = NoOnlineDeals();
    OnlineWanted.current = NoOnlineWanted();
    accounts.clearAll();
  });

  test(
    'dealer posts; grower offers from stock; deal made the usual way',
    () async {
      asDealer();
      final postId = await wanted.post(
        productType: 'RSS 4',
        kg: 1000,
        maxPrice: 196,
      );
      expect(wanted.mine().single.id, postId);
      expect(wanted.forSeller(mohanpur), isEmpty); // not my own

      asGrower();
      stock(500);
      final post = wanted.forSeller(jirania).single;
      expect(post.village, 'Hezamara');
      expect(wanted.mine(), isEmpty);
      expect(
        () => wanted.post(productType: 'RSS 4', kg: 10, maxPrice: 190),
        throwsStateError, // growers don't buy
      );
      expect(
        () => deals.offerToWanted(post, kg: 600, price: 195, pickup: tomorrow),
        throwsStateError, // only 500 kg in stock
      );

      final id = await deals.offerToWanted(
        post,
        kg: 400,
        price: 195,
        pickup: tomorrow,
      );
      // 400 kg held in a listing just for this dealer.
      final held = inv.listings.single;
      expect(held.listedQuantity, 400);
      expect(held.terms!.visibility, ListingVisibility.chosenBuyers);
      expect(market.availableKg('RSS 4'), 100);
      expect(deals.myOfferOnWanted(postId)?.id, id);
      expect(
        () => deals.offerToWanted(post, kg: 50, price: 195, pickup: tomorrow),
        throwsStateError, // one offer at a time
      );
      var d = deals.byId(id)!;
      expect(d.status, OnlineDealStatus.countered);
      expect(deals.statusLine(d), 'Waiting for the buyer');

      // The dealer sees it on their post and takes the price.
      asDealer();
      expect(deals.offersOnWanted(postId).single.id, id);
      expect(deals.myTurn(deals.byId(id)!), 'Answer the counter');
      expect(deals.otherName(deals.byId(id)!), 'Grower in Jirania');
      await deals.accept(id);

      asGrower();
      await deals.accept(id); // the grower confirms last
      d = deals.byId(id)!;
      expect(d.isMade, isTrue);

      // Pickup sells from the held listing.
      asDealer();
      await deals.share(id);
      await deals.weigh(id, 400);
      asGrower();
      await deals.agreeWeight(id);
      expect(SalesService.instance.sales.single.kg, 400);
      expect(
        inv.listings.where((l) => l.status == ListingStatus.active),
        isEmpty,
      );

      // The dealer closes the post: sellers don't see it any more.
      asDealer();
      await wanted.close(postId);
      asGrower();
      expect(wanted.forSeller(jirania), isEmpty);
    },
  );

  test('a cancelled offer frees the held stock', () async {
    asDealer();
    final postId = await wanted.post(
      productType: 'RSS 4',
      kg: 300,
      maxPrice: 196,
    );
    asGrower();
    stock(300);
    final id = await deals.offerToWanted(
      wanted.byId(postId)!,
      kg: 300,
      price: 196,
      pickup: tomorrow,
    );
    expect(market.availableKg('RSS 4'), 0);

    asDealer();
    await deals.cancel(id, 'Price too high');
    asGrower();
    deals.syncBooks(); // the grower's phone sees the cancel
    expect(market.availableKg('RSS 4'), 300);
    expect(inv.listings.single.status, ListingStatus.cancelled);
  });

  testWidgets('grower sees a dealer\'s post in Market and offers on it', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    asDealer();
    final postId = await wanted.post(
      productType: 'RSS 4',
      kg: 800,
      maxPrice: 197,
    );
    asGrower();
    stock(250);

    await tester.pumpWidget(const MaterialApp(home: MarketPage()));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.byKey(Key('online-wanted-$postId')),
      200,
    );
    expect(find.text('Buyers want on RubberLink'), findsOneWidget);
    expect(find.text('You have 250 kg free in My Stock'), findsOneWidget);
    await tester.tap(find.byKey(Key('online-wanted-offer-$postId')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('online-wanted-offer-sheet')), findsOneWidget);
    await tester.tap(find.text('Send offer'));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineDealPage), findsOneWidget);
    expect(find.text('Waiting for the buyer'), findsOneWidget);
    expect(deals.deals.single.kg, 250);
    expect(deals.deals.single.price, 197);
  });
}
