import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/widgets/sheet_widgets.dart';
import 'package:rubberlink_flutter/screens/grower/my_stock_page.dart';

void main() {
  testWidgets('Add Stock opens as a sheet and saves a lot', (tester) async {
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.8125;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: MyStockPage()));

    await tester.tap(find.text('Add Stock'));
    await tester.pumpAndSettle();

    // Sheet is over My Stock, not a new page.
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('My Stock'), findsOneWidget);

    // Saving empty shows the validation error inside the sheet.
    await tester.tap(find.text('Save Stock'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a valid quantity.'), findsOneWidget);

    await tester.enterText(find.widgetWithText(SheetTextField, '500'), '250');
    await tester.enterText(
      find.widgetWithText(SheetTextField, 'Well smoked, dry.'),
      'Dry sheets',
    );
    await tester.ensureVisible(find.text('Save Stock'));
    await tester.tap(find.text('Save Stock'));
    await tester.pumpAndSettle();

    expect(find.byType(BottomSheet), findsNothing);
    expect(find.text('Stock added'), findsOneWidget);
    expect(find.textContaining('LOT-0001'), findsOneWidget);
  });

  testWidgets('Save button stays above the navigation bar', (tester) async {
    // Same screen and 3-button navigation bar as the SM M176B.
    tester.view.physicalSize = const Size(1080, 2340);
    tester.view.devicePixelRatio = 2.8125;
    tester.view.padding = const FakeViewPadding(top: 100, bottom: 135);
    tester.view.viewPadding = const FakeViewPadding(top: 100, bottom: 135);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(const MaterialApp(home: MyStockPage()));
    await tester.tap(find.text('Add Stock'));
    await tester.pumpAndSettle();

    const screenHeight = 2340 / 2.8125;
    const navBarHeight = 135 / 2.8125;
    final button = tester.getRect(
      find.widgetWithText(FilledButton, 'Save Stock'),
    );

    // Visible without scrolling, and fully above the navigation bar.
    expect(button.bottom, lessThanOrEqualTo(screenHeight - navBarHeight));
    expect(button.top, greaterThan(0));
  });
}
