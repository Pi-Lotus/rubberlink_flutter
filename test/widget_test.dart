import 'package:flutter_test/flutter_test.dart';
import 'package:rubberlink_flutter/main.dart';

void main() {
  testWidgets('RubberLink app loads successfully', (WidgetTester tester) async {
    await tester.pumpWidget(const RubberLinkApp());

    expect(find.text('Welcome, Grower!'), findsOneWidget);
    expect(find.text('My Listings'), findsOneWidget);
    expect(find.text('My Stock'), findsOneWidget);
    expect(find.text('Khata'), findsOneWidget);
  });
}
