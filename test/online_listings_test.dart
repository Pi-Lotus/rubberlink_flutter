import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/screens/market/dealer_market_page.dart';
import 'package:rubberlink_flutter/services/account_service.dart';
import 'package:rubberlink_flutter/services/online_listings.dart';

/// An online market with fixed listings, as if loaded from the server.
class FakeOnline extends OnlineListings {
  FakeOnline(this.listings);

  List<OnlineListing> listings;

  void replace(List<OnlineListing> l) {
    listings = l;
    notifyListeners();
  }

  @override
  bool get isOnline => true;

  @override
  List<OnlineListing> forBuyer(List<String>? me) =>
      OnlineListings.nearestFirst(listings, me);
}

OnlineListing listing(
  String id,
  List<String> place, {
  double price = 190,
  String grade = 'RSS 4',
  String role = 'grower',
}) => OnlineListing(
  id: id,
  sellerRole: role,
  listingNumber: 'LST-0001',
  productType: grade,
  kg: 333,
  price: price,
  place: place,
  until: DateTime.now().add(const Duration(days: 5)),
  delivery: 'Buyer picks up',
  payment: 'Full payment on pickup',
);

void main() {
  const jirania = ['Tripura', 'West Tripura', 'Jirania', 'Jirania'];
  const ranirbazar = ['Tripura', 'West Tripura', 'Jirania', 'Ranirbazar'];
  const mohanpur = ['Tripura', 'West Tripura', 'Mohanpur', 'Mohanpur'];
  const pala = ['Kerala', 'Kottayam', 'Pala', 'Ramapuram'];

  tearDown(() => OnlineListings.current = NoOnlineListings());

  test('reads a saved listing, and skips a broken one', () {
    final l = OnlineListing.fromMap('u1_RL-LST-1', {
      'ownerUid': 'u1',
      'sellerRole': 'dealer',
      'listingNumber': 'LST-0007',
      'productType': 'RSS 5',
      'kg': 250,
      'price': 188.5,
      'place': jirania,
      'until': Timestamp.fromDate(DateTime(2026, 12, 5, 18)),
      'delivery': 'Either',
      'payment': 'Within 7 days',
      'status': 'active',
    })!;
    expect(l.byDealer, isTrue);
    expect(l.kg, 250.0);
    expect(l.price, 188.5);
    expect(l.village, 'Jirania');
    expect(l.until, DateTime(2026, 12, 5, 18));
    expect(l.daysLeft(DateTime(2026, 12, 3, 9)), 2);
    expect(l.daysLeft(DateTime(2026, 12, 5, 9)), 0);

    expect(OnlineListing.fromMap('x', {'place': jirania, 'kg': 5}), isNull);
    expect(
      OnlineListing.fromMap('x', {
        'place': ['Tripura'],
        'kg': 5,
        'price': 190,
        'until': Timestamp.now(),
      }),
      isNull,
    );
  });

  test('nearest first: village, block, district, then the rest', () {
    final sorted = OnlineListings.nearestFirst([
      listing('far', pala),
      listing('district', mohanpur),
      listing('block', ranirbazar),
      listing('village-dear', jirania, price: 195),
      listing('village-cheap', jirania, price: 189),
    ], jirania);
    expect(sorted.map((l) => l.id), [
      'village-cheap',
      'village-dear',
      'block',
      'district',
      'far',
    ]);
  });

  testWidgets('dealer sees real listings live, and opens one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    AccountService.instance.create(
      phone: '9000000002',
      role: UserRole.dealer,
      name: 'Dealer B',
      place: jirania,
    );
    final fake = FakeOnline([]);
    OnlineListings.current = fake;

    await tester.pumpWidget(const MaterialApp(home: DealerMarketPage()));
    await tester.pumpAndSettle();
    expect(find.text('For sale on RubberLink'), findsOneWidget);
    expect(find.textContaining('No one has rubber listed'), findsOneWidget);
    expect(find.text('Sample listings (demo)'), findsOneWidget);

    // A grower posts on another phone: it shows up without a refresh.
    fake.replace([listing('u1_RL-LST-1', ranirbazar)]);
    await tester.pumpAndSettle();
    expect(find.text('RSS 4 · 333 kg'), findsOneWidget);
    expect(find.text('Ranirbazar, Jirania · Grower'), findsOneWidget);

    await tester.tap(find.byKey(const Key('online-u1_RL-LST-1')));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('online-price')), findsOneWidget);
    expect(find.text('Make offer · coming next'), findsOneWidget);
    expect(find.textContaining('name and number show'), findsOneWidget);

    // Taken down while open: the page says so.
    fake.replace([]);
    await tester.pumpAndSettle();
    expect(find.textContaining('has ended or was taken down'), findsOneWidget);
  });
}
