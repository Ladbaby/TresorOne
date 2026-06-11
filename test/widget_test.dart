// Widget smoke test for Tresor One app.

import 'package:flutter_test/flutter_test.dart';

import 'package:tresor_one/app.dart';

void main() {
  testWidgets('app launches smoke test', (WidgetTester tester) async {
    // Build our app and trigger a frame.
    await tester.pumpWidget(const TresorApp());

    // Verify that the app shows the Tresor One branding.
    expect(find.text('Tresor One'), findsOneWidget);
  });
}
