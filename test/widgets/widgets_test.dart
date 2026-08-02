import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:tresor_one/widgets/empty_state.dart';
import 'package:tresor_one/widgets/status_badge.dart';
import 'package:tresor_one/widgets/connection_indicator.dart';

void main() {
  group('EmptyState', () {
    testWidgets('shows title and icon', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: EmptyState(
              title: 'No downstreams yet',
              message: 'Create one to get started',
              icon: Icons.add_circle_outline,
            ),
          ),
        ),
      );

      expect(find.text('No downstreams yet'), findsOneWidget);
      expect(find.text('Create one to get started'), findsOneWidget);
      expect(find.byIcon(Icons.add_circle_outline), findsOneWidget);
    });

    testWidgets('works without message', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: EmptyState(title: 'Empty')),
        ),
      );

      expect(find.text('Empty'), findsOneWidget);
      expect(find.byIcon(Icons.inbox_outlined), findsOneWidget);
    });
  });

  group('StatusBadge', () {
    testWidgets('renders without text when enabled', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: StatusBadge(enabled: true))),
      );

      // The badge is now a colored dot — no text label, so the literal
      // strings "Enabled" / "Disabled" never appear in the UI.
      expect(find.text('Enabled'), findsNothing);
      expect(find.text('Disabled'), findsNothing);
      // The semantic label is announced by TalkBack/VoiceOver instead.
      expect(find.bySemanticsLabel('Rule enabled'), findsOneWidget);
    });

    testWidgets('renders without text when disabled', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: StatusBadge(enabled: false))),
      );

      expect(find.text('Enabled'), findsNothing);
      expect(find.text('Disabled'), findsNothing);
      expect(find.bySemanticsLabel('Rule disabled'), findsOneWidget);
    });
  });

  group('ConnectionIndicator', () {
    testWidgets('shows green dot when connected', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ConnectionIndicator(
              host: '127.0.0.1:11510',
              isConnected: true,
            ),
          ),
        ),
      );

      expect(find.text('127.0.0.1:11510'), findsOneWidget);
    });

    testWidgets('shows red dot when disconnected', (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: ConnectionIndicator(host: null, isConnected: false),
          ),
        ),
      );

      expect(find.text('disconnected'), findsOneWidget);
    });
  });
}
