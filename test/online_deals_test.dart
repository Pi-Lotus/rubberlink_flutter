import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/screens/market/market_page.dart';
import 'package:rubberlink_flutter/screens/market/online_deal_page.dart';
import 'package:rubberlink_flutter/services/account_service.dart';
import 'package:rubberlink_flutter/services/market_service.dart';
import 'package:rubberlink_flutter/services/online_deals.dart';
import 'package:rubberlink_flutter/services/online_listings.dart';

/// A pretend server: deals kept in memory, and the test plays either side
/// by changing [myUid] and the signed-in account.
class MemoryDeals extends OnlineDeals {
  final Map<String, Map<String, dynamic>> docs = {};
  String? uid;
  int _next = 0;

  @override
  bool get isOnline => true;

  @override
  String? get myUid => uid;

  @override
  List<OnlineDeal> get deals => [
    for (final e in docs.entries)
      if ((e.value['parties'] as List).contains(uid))
        ?OnlineDeal.fromMap(e.key, e.value),
  ];

  @override
  Future<String> create(Map<String, dynamic> data) async {
    final id = 'deal${++_next}abc';
    docs[id] = {...data, 'createdAt': DateTime.now()};
    notifyListeners();
    return id;
  }

  @override
  Future<void> change(
    String id,
    Map<String, dynamic> changes, {
    Map<String, dynamic>? message,
  }) async {
    final d = docs[id]!;
    d.addAll(changes);
    if (message != null) d['messages'] = [...d['messages'] as List, message];
    notifyListeners();
  }

  Future<void> share(String id) => shareMyName(byId(id)!);
}

void main() {
  const jirania = ['Tripura', 'West Tripura', 'Jirania', 'Jirania'];
  const mohanpur = ['Tripura', 'West Tripura', 'Mohanpur', 'Hezamara'];
  final accounts = AccountService.instance;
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

  final listing = OnlineListing(
    id: 'growerUid_RL-LST-1',
    ownerUid: 'growerUid',
    sellerRole: 'grower',
    listingNumber: 'LST-0001',
    productType: 'RSS 4',
    kg: 400,
    price: 195,
    place: jirania,
    until: DateTime.now().add(const Duration(days: 5)),
    delivery: 'Buyer picks up',
    payment: 'Full payment on pickup',
  );

  void asGrower() {
    server.uid = 'growerUid';
    accounts.useAccount(grower);
  }

  void asDealer() {
    server.uid = 'dealerUid';
    accounts.useAccount(dealer);
  }

  setUp(() {
    server = MemoryDeals();
    OnlineDeals.current = server;
  });
  tearDown(() {
    OnlineDeals.current = NoOnlineDeals();
    accounts.clearAll();
  });

  final tomorrow = DateTime.now().add(const Duration(days: 1));

  test('offer, counter, counter back, agree, grower confirms last', () async {
    asDealer();
    final id = await server.makeOffer(
      listing,
      price: 188,
      kg: 200, // part of the 400 kg
      pickup: tomorrow,
    );
    final mine = server.byId(id)!;
    expect(mine.status, OnlineDealStatus.offered);
    expect(server.myTurn(mine), isNull); // waiting for the grower
    expect(server.otherName(mine), 'Grower in Jirania');
    expect(server.myOpenDealOn(listing.id)?.id, id);

    asGrower();
    var d = server.byId(id)!;
    expect(server.myTurn(d), 'Answer the offer');
    expect(server.needsMe, isTrue);
    expect(server.otherName(d), 'Dealer in Hezamara'); // name hidden
    expect(server.otherPhone(d), isNull);
    expect(() => server.counter(id, 187), throwsStateError); // must be more
    await server.counter(id, 194);
    expect(server.byId(id)!.status, OnlineDealStatus.countered);
    expect(server.needsMe, isFalse);

    asDealer();
    expect(server.myTurn(server.byId(id)!), 'Answer the counter');
    expect(() => server.counter(id, 195), throwsStateError); // must be less
    await server.counter(id, 191);
    asGrower();
    await server.counter(id, 192);
    asDealer();
    await server.accept(id); // takes 192: the grower confirms last
    d = server.byId(id)!;
    expect(d.status, OnlineDealStatus.agreed);
    expect(d.isMade, isFalse);

    asGrower();
    expect(server.myTurn(server.byId(id)!), 'Confirm the deal');
    await server.accept(id);
    d = server.byId(id)!;
    expect(d.status, OnlineDealStatus.confirmed);
    expect(d.price, 192);
    expect(d.kg, 200);
    expect(d.sellerName, 'Bimal Debbarma');
    expect(d.sellerPhone, '+919000000001');
    expect(d.messages.length, 6);

    // The dealer sees the grower's name and number, then shares theirs.
    asDealer();
    expect(server.otherName(server.byId(id)!), 'Bimal Debbarma');
    expect(server.otherPhone(server.byId(id)!), '+919000000001');
    await server.share(id);
    asGrower();
    expect(server.otherName(server.byId(id)!), 'Ratan Das');
    expect(server.otherPhone(server.byId(id)!), '+919000000002');
    expect(server.statusLine(server.byId(id)!), startsWith('Deal made'));
  });

  test('grower takes the first offer: deal made at once', () async {
    asDealer();
    final id = await server.makeOffer(
      listing,
      price: 190,
      kg: 400,
      pickup: tomorrow,
    );
    asGrower();
    await server.accept(id);
    expect(server.byId(id)!.isMade, isTrue);
  });

  test('what isn\'t allowed', () async {
    asGrower();
    expect(
      () => server.makeOffer(listing, price: 190, kg: 10, pickup: tomorrow),
      throwsStateError, // growers only sell
    );
    asDealer();
    expect(
      () => server.makeOffer(listing, price: 190, kg: 401, pickup: tomorrow),
      throwsStateError, // more than listed
    );
    expect(
      () => server.makeOffer(
        listing,
        price: 190,
        kg: 10,
        pickup: DateTime.now().subtract(const Duration(days: 2)),
      ),
      throwsStateError,
    );
    final id = await server.makeOffer(
      listing,
      price: 190,
      kg: 10,
      pickup: tomorrow,
    );
    expect(
      () => server.makeOffer(listing, price: 190, kg: 10, pickup: tomorrow),
      throwsStateError, // one open offer per listing
    );
    expect(() => server.accept(id), throwsStateError); // not my turn

    // Cancelled: a new offer is fine again.
    await server.cancel(id, 'Price too low');
    expect(server.byId(id)!.status, OnlineDealStatus.cancelled);
    expect(server.statusLine(server.byId(id)!), 'You cancelled');
    expect(server.myOpenDealOn(listing.id), isNull);
    asGrower();
    expect(server.statusLine(server.byId(id)!), 'They cancelled');
    expect(() => server.accept(id), throwsStateError);
  });

  testWidgets('grower gets the offer in Market and accepts it', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    MarketService.instance.clearAll();
    asDealer();
    final id = await server.makeOffer(
      listing,
      price: 191,
      kg: 150,
      pickup: tomorrow,
    );
    asGrower();

    await tester.pumpWidget(const MaterialApp(home: MarketPage()));
    await tester.pumpAndSettle();
    expect(find.text('Offers on RubberLink'), findsOneWidget);
    expect(find.text('Dealer in Hezamara · RSS 4 · 150 kg'), findsOneWidget);
    expect(find.text('Answer the offer'), findsOneWidget);

    await tester.tap(find.byKey(Key('online-deal-$id')));
    await tester.pumpAndSettle();
    expect(find.byType(OnlineDealPage), findsOneWidget);
    expect(
      find.text('Names and numbers show once the deal is made.'),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const Key('deal-online-accept')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('online-deal-status')), findsOneWidget);
    expect(find.textContaining('Deal made · pickup'), findsWidgets);
    expect(server.byId(id)!.isMade, isTrue);
  });
}
