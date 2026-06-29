import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/log_level_badge.dart';

void main() {
  group('LogLevelBadge', () {
    testWidgets('renders DEBUG uppercased for debug input', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LogLevelBadge(level: 'debug')),
        ),
      );

      expect(find.text('DEBUG'), findsOneWidget);
    });

    testWidgets('uppercases the level for unknown levels (uses info color)', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: LogLevelBadge(level: 'something-new')),
        ),
      );

      expect(find.text('SOMETHING-NEW'), findsOneWidget);
    });
  });
}
