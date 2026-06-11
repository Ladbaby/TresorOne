// Widget smoke test for Tresor One app.

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:tresor_one/app.dart';
import 'package:tresor_one/main.dart';

void main() {
  testWidgets('app launches smoke test', (WidgetTester tester) async {
    await tester.pumpWidget(const ProviderScope(
      child: AppInitializer(child: TresorApp()),
    ));

    // Verify that the app shows the Tresor One branding.
    expect(find.text('Tresor One'), findsOneWidget);
  });
}
