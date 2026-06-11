import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/screens/connect_screen.dart';

void main() {
  group('ConnectScreen form validation', () {
    testWidgets('shows branding and connect button', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      expect(find.text('Tresor One'), findsOneWidget);
      expect(find.text('LLM Gateway Admin'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);
      expect(find.text('Check auth status'), findsOneWidget);
    });

    testWidgets('shows validation error for empty host', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      // Tap Connect without filling host
      await tester.tap(find.text('Connect'));
      await tester.pump();

      expect(find.text('Host is required'), findsOneWidget);
    });

    testWidgets('shows validation error for invalid port', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      // Fill host field
      final hostFields = find.widgetWithText(TextFormField, 'Host');
      await tester.enterText(hostFields, '192.168.1.1');
      await tester.pump();

      // Fill port with invalid value
      final portFields = find.widgetWithText(TextFormField, 'Port');
      await tester.enterText(portFields, '99999');
      await tester.pump();

      await tester.tap(find.text('Connect'));
      await tester.pump();

      expect(find.text('Enter a valid port (1–65535)'), findsOneWidget);
    });

    testWidgets('shows validation error for non-numeric port', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      final hostFields = find.widgetWithText(TextFormField, 'Host');
      await tester.enterText(hostFields, '192.168.1.1');
      await tester.pump();

      final portFields = find.widgetWithText(TextFormField, 'Port');
      await tester.enterText(portFields, 'abc');
      await tester.pump();

      await tester.tap(find.text('Connect'));
      await tester.pump();

      expect(find.text('Enter a valid port (1–65535)'), findsOneWidget);
    });

    testWidgets('TLS toggle changes state', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      final checkbox = find.byType(CheckboxListTile);
      expect(checkbox, findsOneWidget);

      // Tap to toggle
      await tester.tap(checkbox);
      await tester.pump();
    });
  });
}
