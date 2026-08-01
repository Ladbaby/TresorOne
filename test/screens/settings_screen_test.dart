import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/providers/local_mode_provider.dart';
import 'package:tresor_one/screens/settings/settings_screen.dart';

import '../../test_helpers.dart';

void main() {
  testWidgets('SettingsScreen mobile layout has More section at top', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionNotifierProvider.overrideWith(
            (ref) => ConnectionState.connected(
              config: ConnectionConfig.local(),
              token: 'test-token',
            ),
          ),
          localModeNotifierProvider.overrideWith(
            (ref) => LocalModeState.initial(),
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(360, 800)),
            child: const SettingsScreen(),
          ),
        ),
      ),
    );

    await tester.pump();

    // More section header should be first visible text
    expect(find.text('More'), findsOneWidget);
    // More section subtitle
    expect(
      find.textContaining('not shown in the bottom navigation'),
      findsOneWidget,
    );
    // Logs entry in More section
    expect(find.text('Logs'), findsOneWidget);
    // About entry in More section
    expect(find.text('About'), findsOneWidget);

    // Settings section header should appear after More
    expect(
      find.text('Settings'),
      findsNWidgets(2),
    ); // One in AppBar title, one in section header

    // All setting entries should be present
    expect(find.text('Outbound Proxy'), findsOneWidget);
    expect(find.text('API Keys'), findsOneWidget);
    expect(find.text('Log Level'), findsOneWidget);
    expect(find.text('Payload Capture'), findsOneWidget);
    expect(find.text('Retry'), findsOneWidget);
    expect(find.text('Admin Password'), findsOneWidget);
    expect(find.text('Theme'), findsOneWidget);
    // Accent Color merged into Theme entry
    expect(find.text('Accent Color'), findsNothing);
    expect(find.text('Haptic Feedback'), findsOneWidget);
    expect(find.text('Default Tab'), findsOneWidget);

    // Verify More section is at top (appears before Settings section)
    final moreIndex = tester.getTop(find.text('More')).dy;
    final settingsIndex = tester.getTop(find.text('Settings').last).dy;
    expect(moreIndex, lessThan(settingsIndex));

    // Verify chevron icons exist (indicates navigation)
    expect(
      find.byIcon(Icons.chevron_right),
      findsNWidgets(11),
    ); // 2 More + 9 Settings (Accent Color merged into Theme)
  });

  testWidgets('SettingsScreen desktop layout has no More section', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connectionNotifierProvider.overrideWith(
            (ref) => ConnectionState.connected(
              config: ConnectionConfig.local(),
              token: 'test-token',
            ),
          ),
          localModeNotifierProvider.overrideWith(
            (ref) => LocalModeState.initial(),
          ),
        ],
        child: MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(size: Size(1200, 800)),
            child: const SettingsScreen(),
          ),
        ),
      ),
    );

    await tester.pump();

    // More section should NOT appear on desktop
    expect(find.text('More'), findsNothing);
    // Settings section header should be first
    expect(
      find.text('Settings'),
      findsNWidgets(2),
    ); // One in AppBar title, one in section header

    // All setting entries should still be present
    expect(find.text('Outbound Proxy'), findsOneWidget);
    expect(find.text('API Keys'), findsOneWidget);

    // Only 9 chevron icons (settings only, no More section, Accent Color merged)
    expect(find.byIcon(Icons.chevron_right), findsNWidgets(9));
  });
}
