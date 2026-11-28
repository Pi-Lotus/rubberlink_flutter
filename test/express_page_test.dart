import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/screens/grower/express_page.dart';

/// The Express logo and pages animate forever, so these tests pump fixed
/// times instead of pumpAndSettle.
Future<void> openExpress(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1080, 2400);
  tester.view.devicePixelRatio = 2.75;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(const MaterialApp(home: ExpressPage()));
  await tester.pump(const Duration(seconds: 2));
}

Future<void> settle(WidgetTester tester) async {
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 600));
}

void main() {
  testWidgets('home shows the moving cards and vehicles', (tester) async {
    await openExpress(tester);
    for (final name in [
      'Rubber',
      'Farm supplies',
      'Shop goods',
      'Household',
      'Anything else',
      'Bike',
      'E-rickshaw',
      'Pickup',
      'My places',
      'Past trips',
    ]) {
      expect(find.text(name), findsWidgets, reason: name);
    }
  });

  testWidgets('Farm supplies opens Work in progress', (tester) async {
    await openExpress(tester);
    await tester.tap(find.text('Farm supplies'));
    await settle(tester);
    expect(find.text('WORK IN PROGRESS'), findsOneWidget);
    expect(find.text('We’re building this'), findsOneWidget);

    await tester.tap(find.text('Notify me'));
    await settle(tester);
    expect(find.text('We’ll let you know ✓'), findsOneWidget);

    // A second tap goes back to Express.
    await tester.tap(find.text('We’ll let you know ✓'));
    await settle(tester);
    expect(find.text('WORK IN PROGRESS'), findsNothing);
    expect(find.text('Move anything, on demand'), findsOneWidget);
  });

  testWidgets('Bike opens Coming soon in your area', (tester) async {
    await openExpress(tester);
    await tester.tap(find.text('Bike'));
    await settle(tester);
    expect(find.text('COMING SOON'), findsOneWidget);
    expect(find.text('Coming soon in your area'), findsOneWidget);
    expect(find.textContaining('Bike rides (up to 100 kg)'), findsOneWidget);

    await tester.tap(find.text('Notify me'));
    await settle(tester);
    expect(find.text('We’ll let you know ✓'), findsOneWidget);
  });

  testWidgets('Rubber opens the Rubber page', (tester) async {
    await openExpress(tester);
    await tester.tap(find.text('Rubber'));
    await settle(tester);
    expect(find.text('Orders to move'), findsOneWidget);
    expect(find.text('From your stock'), findsOneWidget);
    expect(find.text('+ Move rubber somewhere else'), findsOneWidget);
  });
}
