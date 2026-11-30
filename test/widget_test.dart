import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/main.dart';
import 'package:rubberlink_flutter/services/account_service.dart';

void main() {
  setUp(() => AccountService.instance.clearAll());

  testWidgets('New phone: the app opens on sign-up', (tester) async {
    await tester.pumpWidget(const RubberLinkApp());
    expect(find.text('Your phone number'), findsOneWidget);
  });

  testWidgets('Signed-in grower: the app loads Home', (tester) async {
    AccountService.instance.create(
      phone: '9812345621',
      role: UserRole.grower,
      name: 'Bimal Debbarma',
      place: ['Tripura', 'West Tripura', 'Jirania', 'Jirania'],
    );
    await tester.pumpWidget(const RubberLinkApp());

    expect(find.text('Welcome, Bimal!'), findsOneWidget);
    expect(find.text('My Listings'), findsOneWidget);
    expect(find.text('My Stock'), findsOneWidget);
    expect(find.text('Khata'), findsOneWidget);

    // Market is the first tile: left of My Stock, on the same row.
    final market = tester.getTopLeft(find.byKey(const Key('grower-market')));
    final stock = tester.getTopLeft(find.text('My Stock'));
    expect(market.dx, lessThan(stock.dx));
    expect(
      tester.getCenter(find.text('Market')).dy,
      closeTo(tester.getCenter(find.text('My Stock')).dy, 1),
    );
  });
}
