import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/screens/about/about_screen.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/models/daemon_version.dart';
import 'package:tresor_one/providers/connection_provider.dart' as connection;

class _Connection extends connection.ConnectionNotifier {
  final connection.ConnectionState initial;
  _Connection(this.initial);

  @override
  connection.ConnectionState build() => initial;
}

void main() {
  group('AboutScreen', () {
    for (final width in [390.0, 1200.0]) {
      testWidgets('reports connected daemon separately at width $width', (
        tester,
      ) async {
        await tester.binding.setSurfaceSize(Size(width, 1400));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        final state = connection.ConnectionState(
          config: ConnectionConfig.remote(
            endpoint: 'https://daemon.example:8080',
          ),
          token: 'secret-never-display',
          isConnected: true,
          daemonVersion: const DaemonVersion(
            version: 'v0.11.0',
            buildTime: '2026-10-01T10:00:00Z',
          ),
        );
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              connection.connectionNotifierProvider.overrideWith(
                () => _Connection(state),
              ),
            ],
            child: const MaterialApp(home: AboutScreen()),
          ),
        );
        expect(find.text('Version 0.4.5'), findsOneWidget);
        expect(find.text('v0.11.0'), findsOneWidget);
        expect(find.text('2026-10-01T10:00:00Z'), findsOneWidget);
        expect(find.text('https://daemon.example:8080'), findsOneWidget);
        expect(find.text('secret-never-display'), findsNothing);
        expect(tester.takeException(), isNull);
      });
    }

    testWidgets('missing optional metadata is explicitly unknown', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(
              () => _Connection(
                connection.ConnectionState.connected(
                  config: const ConnectionConfig(
                    host: '127.0.0.1',
                    port: 11510,
                  ),
                  token: '',
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: AboutScreen()),
        ),
      );
      expect(find.text('Unknown / unavailable'), findsNWidgets(2));
      expect(find.textContaining('compatibility'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('disconnected state does not display stale daemon metadata', (
      tester,
    ) async {
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            connection.connectionNotifierProvider.overrideWith(
              () => _Connection(
                const connection.ConnectionState(
                  config: ConnectionConfig(host: '127.0.0.1', port: 11510),
                  daemonVersion: DaemonVersion(version: 'stale-version'),
                ),
              ),
            ),
          ],
          child: const MaterialApp(home: AboutScreen()),
        ),
      );
      expect(find.text('No daemon connected'), findsOneWidget);
      expect(find.text('stale-version'), findsNothing);
    });
    testWidgets('renders all sections without layout exceptions', (
      tester,
    ) async {
      // Force a finite surface size so the test harness gives the screen a
      // bounded viewport. Without this, the default test viewport is 800x600
      // with no surfaceSize, and the layout chain produces the same
      // RenderFlex exceptions the user sees at runtime.
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: AboutScreen())),
        ),
      );

      // If these section headers render, the layout chain is healthy.
      expect(find.text('TresorOne'), findsOneWidget);
      expect(find.textContaining('Version'), findsOneWidget);
      expect(find.text('Build Information'), findsOneWidget);
      expect(find.text('Links'), findsOneWidget);
    });

    testWidgets('license line uses MIT (not Apache 2.0)', (tester) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: AboutScreen())),
        ),
      );

      expect(
        find.text('Built with Flutter. TresorOne is licensed under MIT.'),
        findsOneWidget,
      );
      expect(find.textContaining('Apache'), findsNothing);
    });

    testWidgets('shows fallback version 0.4.5 when no APP_VERSION define', (
      tester,
    ) async {
      await tester.binding.setSurfaceSize(const Size(1200, 1200));
      addTearDown(() => tester.binding.setSurfaceSize(null));

      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(home: Scaffold(body: AboutScreen())),
        ),
      );

      expect(find.text('Version 0.4.5'), findsOneWidget);
    });
  });

  testWidgets('lists the daemon provider dialects when reported', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = connection.ConnectionState(
      config: ConnectionConfig.remote(endpoint: 'https://daemon.example:8080'),
      token: 'secret-never-display',
      isConnected: true,
      daemonVersion: const DaemonVersion(
        version: 'v0.13.0',
        wireAdapters: ['chatgpt', 'grok'],
      ),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection(state),
          ),
        ],
        child: const MaterialApp(home: AboutScreen()),
      ),
    );
    await tester.pumpAndSettle();
    // Display-only data, but it is what makes a missing dialect diagnosable.
    expect(find.text('Provider dialects'), findsOneWidget);
    expect(find.text('chatgpt, grok'), findsOneWidget);
  });

  testWidgets('omits the dialects row when the daemon reports none', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(1200, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final state = connection.ConnectionState(
      config: ConnectionConfig.remote(endpoint: 'https://daemon.example:8080'),
      token: 'secret-never-display',
      isConnected: true,
      daemonVersion: const DaemonVersion(version: 'v0.12.1'),
    );
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          connection.connectionNotifierProvider.overrideWith(
            () => _Connection(state),
          ),
        ],
        child: const MaterialApp(home: AboutScreen()),
      ),
    );
    await tester.pumpAndSettle();
    // An older daemon must not show an empty row.
    expect(find.text('Provider dialects'), findsNothing);
    expect(find.text('Daemon version'), findsOneWidget);
  });
}
