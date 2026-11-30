import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/main.dart';
import 'package:rubberlink_flutter/models/market.dart';
import 'package:rubberlink_flutter/services/account_service.dart';
import 'package:rubberlink_flutter/services/market_service.dart';
import 'package:rubberlink_flutter/services/purchase_service.dart';

void main() {
  final accounts = AccountService.instance;
  setUp(accounts.clearAll);

  const jirania = ['Tripura', 'West Tripura', 'Jirania', 'Jirania'];

  group('account', () {
    test('checks phone, code, name and place', () {
      expect(() => AccountService.checkPhone('98123'), throwsStateError);
      expect(AccountService.checkPhone('98123 45621'), '9812345621');
      expect(() => AccountService.checkCode('123'), throwsStateError);
      AccountService.checkCode('482193');
      expect(
        () => accounts.create(
          phone: '9812345621',
          role: UserRole.grower,
          name: ' ',
          place: jirania,
        ),
        throwsStateError,
      );
      // A village that isn't in that block.
      expect(
        () => accounts.create(
          phone: '9812345621',
          role: UserRole.grower,
          name: 'Bimal',
          place: ['Tripura', 'West Tripura', 'Jirania', 'Pala'],
        ),
        throwsStateError,
      );
    });

    test('create, sign out, sign back in with the same number', () {
      final a = accounts.create(
        phone: '98123 45621',
        role: UserRole.grower,
        name: 'Bimal Debbarma',
        extra2: '650',
        place: jirania,
      );
      expect(accounts.signedIn, isTrue);
      expect(a.initials, 'BD');
      expect(a.phoneShown, '98123 45621');
      expect(a.showNumber, isFalse); // hidden until turned on
      accounts.signOut();
      expect(accounts.signedIn, isFalse);
      expect(accounts.knows('9812345621'), isTrue);
      expect(accounts.knows('9000000000'), isFalse);
      accounts.signIn('9812345621');
      expect(accounts.signedIn, isTrue);
    });

    test('for now the role switches back and forth, keeping details', () {
      expect(AccountService.freeRoleSwitch, isTrue);
      accounts.create(
        phone: '9812345621',
        role: UserRole.grower,
        name: 'Bimal',
        extra1: 'Debbarma Garden',
        place: jirania,
      );
      accounts.switchRole();
      expect(accounts.account!.role, UserRole.dealer);
      accounts.switchRole();
      accounts.switchRole();
      expect(accounts.account!.role, UserRole.dealer);
      expect(accounts.account!.extra1, 'Debbarma Garden');
    });

    test('saved and loaded', () {
      accounts.create(
        phone: '9812345621',
        role: UserRole.dealer,
        name: 'Ratan Das',
        extra2: 'TL/2026/0451',
        place: ['Kerala', 'Kottayam', 'Pala', 'Ramapuram'],
      );
      accounts.setShowNumber(true);
      final saved = jsonDecode(jsonEncode(accounts.exportState())) as Map;
      accounts.clearAll();
      expect(accounts.signedIn, isFalse);
      accounts.importState(Map<String, dynamic>.from(saved));
      final a = accounts.account!;
      expect(accounts.signedIn, isTrue);
      expect(a.role, UserRole.dealer);
      expect(a.extra2, 'TL/2026/0451');
      expect(a.village, 'Ramapuram');
      expect(a.showNumber, isTrue);
    });
  });

  testWidgets('sign up as a grower, then sign out', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(const RubberLinkApp());

    Future<void> next() async {
      await tester.tap(find.byKey(const Key('signup-next')));
      await tester.pumpAndSettle();
    }

    Future<void> type(String key, String text) => tester.enterText(
      find.descendant(
        of: find.byKey(Key(key)),
        matching: find.byType(TextField),
      ),
      text,
    );

    await next(); // empty number
    expect(find.text('Enter your 10-digit mobile number.'), findsOneWidget);
    await type('signup-phone', '9812345621');
    await next();
    await type('signup-code', '482193');
    await next();
    await tester.tap(find.byKey(const Key('role-grower')));
    await tester.pump();
    await next();
    await type('signup-name', 'Bimal Debbarma');
    await next();

    // Place: the village waits for the block.
    await next();
    expect(find.text('Pick your village.'), findsOneWidget);
    for (final (i, pick) in jirania.indexed) {
      await tester.tap(find.byKey(Key('place-$i')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, pick).first);
      await tester.pumpAndSettle();
    }
    await next(); // Finish

    expect(find.text('Welcome, Bimal!'), findsOneWidget);
    expect(accounts.account!.placeShort, 'Jirania, West Tripura');

    // Account tab, then sign out.
    await tester.tap(find.text('Account'));
    await tester.pumpAndSettle();
    expect(find.byKey(const Key('account-name')), findsOneWidget);
    await tester.tap(find.byKey(const Key('account-sign-out')));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(TextButton, 'Sign out'));
    await tester.pumpAndSettle();
    expect(find.text('Your phone number'), findsOneWidget);

    // Same number again: straight back to Home after the code.
    await type('signup-phone', '9812345621');
    await next();
    await type('signup-code', '111111');
    await next();
    expect(find.text('Welcome, Bimal!'), findsOneWidget);
  });

  testWidgets('a dealer gets the dealer home; switch back and forth', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    accounts.create(
      phone: '9812345621',
      role: UserRole.dealer,
      name: 'Ratan Das',
      place: jirania,
    );
    await tester.pumpWidget(const RubberLinkApp());
    expect(find.byKey(const Key('dealer-market')), findsOneWidget);
    expect(find.text('Welcome, Ratan!'), findsOneWidget);
    for (final t in ['My Stock', 'My Listings', 'Parties', 'Khata']) {
      expect(find.text(t), findsOneWidget);
    }
    expect(find.text('My Tappers'), findsNothing); // grower only
    expect(find.text('Purchases'), findsNothing); // a tab in Khata

    Future<void> switchRole() async {
      await tester.tap(find.text('Account'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('account-role')),
        200,
      );
      await tester.tap(find.byKey(const Key('account-role')));
      await tester.pumpAndSettle();
    }

    await switchRole(); // → Grower
    expect(find.text('My Tappers'), findsOneWidget);
    expect(find.byKey(const Key('dealer-market')), findsNothing);
    await switchRole(); // → Dealer
    expect(find.byKey(const Key('dealer-market')), findsOneWidget);
  });

  testWidgets('dealer Market: make an offer on a listing', (tester) async {
    tester.view.physicalSize = const Size(1080, 2400);
    tester.view.devicePixelRatio = 2.6;
    addTearDown(tester.view.reset);
    MarketService.instance.clearAll();
    PurchaseService.instance.clearAll();
    accounts.create(
      phone: '9812345621',
      role: UserRole.dealer,
      name: 'Ratan Das',
      place: jirania,
    );
    await tester.pumpWidget(const RubberLinkApp());
    await tester.tap(find.byKey(const Key('dealer-market')));
    await tester.pumpAndSettle();
    expect(find.text('For sale near you'), findsOneWidget);
    expect(find.text('Post what you want'), findsOneWidget);

    await tester.tap(find.byKey(const Key('sample-SL1')));
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('make-offer')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Send offer')); // at the asking price
    await tester.pumpAndSettle();
    // The grower takes it: the deal page opens, ready to weigh.
    expect(find.byKey(const Key('deal-weigh')), findsOneWidget);
    expect(
      MarketService.instance.dealsFor(MarketSide.buying).single.status,
      DealStatus.confirmed,
    );
  });
}
