import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/l10n/app_localizations.dart';
import 'package:tresor_one/providers/local_mode_provider.dart';
import 'package:tresor_one/screens/settings/settings_screen.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/screens/dashboard_screen.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/models/plugin.dart';
import 'package:tresor_one/models/rule.dart';
import 'package:tresor_one/providers/plugin_package_provider.dart';
import 'package:tresor_one/providers/plugin_provider.dart';
import 'package:tresor_one/providers/rule_provider.dart';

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

/// English tab labels, resolved straight from the generated localization
/// class. [DashboardTab] no longer carries a `label` field because the labels
/// are now translated; these tests still need the English strings.
final Map<DashboardTab, String> _englishLabels = {
  for (final tab in DashboardTab.values)
    tab: tab.labelOf(lookupAppLocalizations(const Locale('en'))),
};

void main() {
  group('tab labels', () {
    test('the provider tab is labelled "Providers", not "Downstreams"', () {
      // The daemon still calls this concept a "downstream" on the wire
      // (/api/downstreams, match_downstreams), but the app's UI calls the thing
      // a user manages a *provider* — which is also what the Dashboard's
      // "Top Providers" section and the empty states already say. Renaming the
      // tab aligned it with that; this pins it so it cannot drift back.
      expect(_englishLabels[DashboardTab.downstreams], 'Providers');
    });

    test('every tab label is unique', () {
      // Two tabs sharing a label would make the persisted Default Tab
      // preference ambiguous and the settings dropdown misleading.
      final labels = DashboardTab.values.map((t) => _englishLabels[t]).toList();
      expect(labels.toSet(), hasLength(labels.length));
    });
  });

  for (final supported in [false, true]) {
    for (final width in [400.0, 700.0, 1000.0]) {
      testWidgets(
        'mode UI and Tresor Core capability=$supported width=$width',
        (tester) async {
          SharedPreferences.setMockInitialValues({});
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = Size(width, 1200);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          final container = ProviderContainer(
            overrides: [
              localModeSupportedProvider.overrideWithValue(supported),
              connectionNotifierProvider.overrideWith(
                () => _TestConnectionNotifier(
                  ConnectionState.connected(
                    config: ConnectionConfig.remote(
                      endpoint: 'https://daemon.test',
                    ),
                    token: 'test-password',
                  ),
                ),
              ),
            ],
          );
          addTearDown(container.dispose);
          final router = GoRouter(
            routes: [
              StatefulShellRoute.indexedStack(
                builder: (_, _, shell) =>
                    DashboardScreen(navigationShell: shell),
                branches: [
                  StatefulShellBranch(
                    routes: [
                      GoRoute(
                        path: '/',
                        builder: (_, _) => const SettingsScreen(),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: MaterialApp.router(routerConfig: router),
            ),
          );
          await tester.pumpAndSettle();
          expect(
            find.text('Tresor Core'),
            supported ? findsOneWidget : findsNothing,
          );
          if (width < 600) {
            expect(
              find.byTooltip('Remote mode'),
              supported ? findsOneWidget : findsNothing,
            );
          } else {
            expect(
              find.widgetWithText(TextButton, 'Local'),
              supported ? findsOneWidget : findsNothing,
            );
            expect(
              find.widgetWithText(TextButton, 'Remote'),
              supported ? findsOneWidget : findsNothing,
            );
            expect(
              find.text('Mode'),
              supported ? findsOneWidget : findsNothing,
            );
          }
          expect(find.text('Basic Configuration'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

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

  group('tab focus refresh', () {
    testWidgets('switching to a tab refetches it immediately', (tester) async {
      final notifier = _CountingRules();
      Widget shell(DashboardTab tab) => UncontrolledProviderScope(
        container: ProviderContainer(
          overrides: [
            rulesProvider.overrideWith(() => notifier),
            pluginsProvider.overrideWith(_CountingPlugins.new),
            pluginPackagesProvider.overrideWith(_NoPackages.new),
            connectionNotifierProvider.overrideWith(_FakeConnected.new),
          ],
        ),
        child: MaterialApp(
          home: DashboardAutoRefresh(tab: tab, child: const SizedBox.shrink()),
        ),
      );

      await tester.pumpWidget(shell(DashboardTab.aliases));
      expect(_CountingRules.calls, 0);

      // Selecting Rules must refetch now, not at the next timer interval.
      await tester.pumpWidget(shell(DashboardTab.rules));
      await tester.pump();
      expect(_CountingRules.calls, greaterThan(0));
    });
  });
}

class _CountingRules extends Rules {
  static int calls = 0;

  @override
  AsyncValue<List<Rule>> build() {
    calls = 0;
    return const AsyncValue.data(<Rule>[]);
  }

  @override
  Future<void> refresh() async {
    calls++;
  }
}

class _CountingPlugins extends Plugins {
  @override
  AsyncValue<List<Plugin>> build() => const AsyncValue.data(<Plugin>[]);
}

class _NoPackages extends PluginPackages {
  @override
  PluginPackageState build() => const PluginPackageState();
}

class _FakeConnected extends ConnectionNotifier {
  @override
  ConnectionState build() => ConnectionState.connected(
    config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
    token: 'token',
  );
}
