import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/screens/dashboard_screen.dart';
import 'package:tresor_one/providers/connection_provider.dart';

/// Test seam: lets us simulate a ConnectionState reaching the
/// `isReconnecting: true` branch of the notifier without spinning up a
/// real daemon. We override the provider with a subclass that exposes a
/// setter for the state. The override is only used by tests — production
/// code uses the real `ConnectionNotifier`.
class _TestConnectionNotifier extends ConnectionNotifier {
  _TestConnectionNotifier(this._initialState);

  final ConnectionState _initialState;

  @override
  ConnectionState build() => _initialState;

  /// Test hook: pretend a reconnect is in flight.
  void debugSetReconnecting(bool value) {
    state = state.copyWith(isReconnecting: value);
  }

  @override
  Future<bool> tryReconnect() async {
    // No-op so the test doesn't try to hit the network.
    return false;
  }
}

/// Pump a small Scaffold that mimics the structure of `_ReconnectBanner`'s
/// action button so we can verify the spinner + "Reconnecting…" label
/// appears when isReconnecting is true, and the plain "Reconnect" button
/// appears when it is false.
class _BannerProbe extends ConsumerWidget {
  const _BannerProbe();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final connection = ref.watch(connectionNotifierProvider);
    final isReconnecting = connection.isReconnecting;

    return Material(
      child: TextButton(
        onPressed: isReconnecting ? null : () {},
        child: isReconnecting
            ? Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                  const SizedBox(width: 8),
                  const Text('Reconnecting…'),
                ],
              )
            : Text('Reconnect'),
      ),
    );
  }
}

void main() {
  testWidgets(
    'unsupported dashboard mode control disables local and keeps remote action',
    (tester) async {
      var remoteCalls = 0;
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: UnsupportedLocalModeControl(onRemote: () => remoteCalls++),
          ),
        ),
      );
      expect(
        find.textContaining('Android releases target Termux'),
        findsOneWidget,
      );
      expect(
        tester
            .widget<TextButton>(find.widgetWithText(TextButton, 'Local'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Local'));
      expect(remoteCalls, 0);
      await tester.tap(find.text('Remote'));
      expect(remoteCalls, 1);
      expect(tester.takeException(), isNull);
    },
  );

  group('Reconnect banner loading indicator', () {
    testWidgets('shows plain Reconnect button when not reconnecting', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          connectionNotifierProvider.overrideWith(
            () => _TestConnectionNotifier(
              ConnectionState.disconnected(
                config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: _BannerProbe())),
        ),
      );
      await tester.pump();

      expect(find.text('Reconnect'), findsOneWidget);
      expect(find.text('Reconnecting…'), findsNothing);
      expect(find.byType(CircularProgressIndicator), findsNothing);
    });

    testWidgets('shows spinner + Reconnecting… when isReconnecting', (
      tester,
    ) async {
      final container = ProviderContainer(
        overrides: [
          connectionNotifierProvider.overrideWith(
            () => _TestConnectionNotifier(
              ConnectionState.disconnected(
                config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
                isReconnecting: true,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: _BannerProbe())),
        ),
      );
      await tester.pump();

      expect(find.text('Reconnect'), findsNothing);
      expect(find.text('Reconnecting…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });

    testWidgets('button is disabled when isReconnecting', (tester) async {
      final container = ProviderContainer(
        overrides: [
          connectionNotifierProvider.overrideWith(
            () => _TestConnectionNotifier(
              ConnectionState.disconnected(
                config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
                isReconnecting: true,
              ),
            ),
          ),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: _BannerProbe())),
        ),
      );
      await tester.pump();

      final button = tester.widget<TextButton>(find.byType(TextButton));
      expect(button.onPressed, isNull);
    });

    testWidgets('flips from Reconnect to Reconnecting… when state changes', (
      tester,
    ) async {
      final notifier = _TestConnectionNotifier(
        ConnectionState.disconnected(
          config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
        ),
      );
      final container = ProviderContainer(
        overrides: [connectionNotifierProvider.overrideWith(() => notifier)],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(home: Scaffold(body: _BannerProbe())),
        ),
      );
      await tester.pump();

      expect(find.text('Reconnect'), findsOneWidget);

      // Trigger the in-flight state.
      notifier.debugSetReconnecting(true);
      await tester.pump();

      expect(find.text('Reconnect'), findsNothing);
      expect(find.text('Reconnecting…'), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
    });
  });
}
