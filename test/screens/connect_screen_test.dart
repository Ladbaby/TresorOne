import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/screens/connect_screen.dart';

void main() {
  testWidgets(
    'unsupported local capability opens remote and disables local selection',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(800, 1200);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: ConnectScreen(localModeSupported: false)),
        ),
      );
      await tester.pump();
      expect(find.text('Remote Connection'), findsOneWidget);
      expect(find.text('Start Local Mode'), findsNothing);
      expect(
        find.textContaining('Android releases target Termux'),
        findsOneWidget,
      );
      final selector = tester.widget<SegmentedButton<String>>(
        find.byType(SegmentedButton<String>),
      );
      expect(selector.selected, {'advanced'});
      expect(selector.segments.first.enabled, isFalse);
      await tester.tap(find.text('Default'));
      await tester.pump();
      expect(find.text('Remote Connection'), findsOneWidget);
      expect(find.text('Start Local Mode'), findsNothing);
      expect(find.widgetWithText(TextFormField, 'Endpoint'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Endpoint'),
        '',
      );
      await tester.tap(find.text('Connect'));
      await tester.pump();
      expect(
        find.text('Enter a valid endpoint (e.g. http://host:port)'),
        findsOneWidget,
      );
    },
  );

  group('ConnectScreen mode selector', () {
    testWidgets('shows branding and mode selector', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      expect(find.text('TresorOne'), findsOneWidget);
      expect(find.text('LLM Gateway Admin'), findsOneWidget);
      expect(find.text('Default'), findsOneWidget);
      expect(find.text('Advanced'), findsOneWidget);
    });

    testWidgets('default mode shows local mode card', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      // Default mode should be selected by default
      expect(find.text('Local Mode'), findsOneWidget);
      expect(find.text('Start Local Mode'), findsOneWidget);
    });

    testWidgets('switching to advanced shows remote form', (tester) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      // Tap Advanced segment
      await tester.tap(find.text('Advanced'));
      await tester.pump();

      expect(find.text('Remote Connection'), findsOneWidget);
      expect(find.text('Connect'), findsOneWidget);
    });

    testWidgets('switching back to default shows local mode card', (
      tester,
    ) async {
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );

      // Switch to Advanced
      await tester.tap(find.text('Advanced'));
      await tester.pump();

      // Switch back to Default
      await tester.tap(find.text('Default'));
      await tester.pump();

      expect(find.text('Local Mode'), findsOneWidget);
      expect(find.text('Remote Connection'), findsNothing);
    });
  });

  group('ConnectScreen advanced mode validation', () {
    /// Helper: pump the screen inside a MediaQuery with a tall viewport so
    /// the Connect button is within the test hit area.
    Future<void> _pumpTall(WidgetTester tester) async {
      tester.view.devicePixelRatio = 1.0;
      tester.view.physicalSize = const Size(800, 1200);
      await tester.pump();
      await tester.pumpWidget(
        const ProviderScope(child: MaterialApp(home: ConnectScreen())),
      );
    }

    testWidgets('shows validation error for empty endpoint', (tester) async {
      await _pumpTall(tester);

      // Switch to Advanced mode
      await tester.tap(find.text('Advanced'));
      await tester.pump();

      // Clear endpoint field
      final endpointField = find.widgetWithText(TextFormField, 'Endpoint');
      await tester.enterText(endpointField, '');
      await tester.pump();

      // Tap Connect
      await tester.tap(find.text('Connect'));
      await tester.pump();

      expect(
        find.text('Enter a valid endpoint (e.g. http://host:port)'),
        findsOneWidget,
      );
    });

    testWidgets('shows validation error for missing protocol', (tester) async {
      await _pumpTall(tester);

      // Switch to Advanced mode
      await tester.tap(find.text('Advanced'));
      await tester.pump();

      // Enter endpoint without protocol
      final endpointField = find.widgetWithText(TextFormField, 'Endpoint');
      await tester.enterText(endpointField, 'myserver:8080');
      await tester.pump();

      await tester.tap(find.text('Connect'));
      await tester.pump();

      expect(
        find.text('Enter a valid endpoint (e.g. http://host:port)'),
        findsOneWidget,
      );
    });

    testWidgets('accepts valid HTTP endpoint', (tester) async {
      await _pumpTall(tester);

      // Switch to Advanced mode
      await tester.tap(find.text('Advanced'));
      await tester.pump();

      // Enter valid endpoint
      final endpointField = find.widgetWithText(TextFormField, 'Endpoint');
      await tester.enterText(endpointField, 'http://192.168.1.1:11510');
      await tester.pump();

      // The error message should not appear
      expect(
        find.text('Endpoint must start with http:// or https://'),
        findsNothing,
      );
    });

    testWidgets('accepts valid HTTPS endpoint', (tester) async {
      await _pumpTall(tester);

      // Switch to Advanced mode
      await tester.tap(find.text('Advanced'));
      await tester.pump();

      // Enter valid HTTPS endpoint
      final endpointField = find.widgetWithText(TextFormField, 'Endpoint');
      await tester.enterText(endpointField, 'https://my-server.com:443');
      await tester.pump();

      expect(
        find.text('Endpoint must start with http:// or https://'),
        findsNothing,
      );
    });
  });
}
