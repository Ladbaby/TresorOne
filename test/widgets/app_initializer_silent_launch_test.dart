import 'dart:async';

import 'package:flutter/material.dart' hide ConnectionState;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tray_manager/tray_manager.dart';
import 'package:tresor_one/app.dart';
import 'package:tresor_one/main.dart';
import 'package:tresor_one/models/connection_config.dart';
import 'package:tresor_one/providers/connection_provider.dart';
import 'package:tresor_one/providers/local_mode_provider.dart';
import 'package:tresor_one/providers/silent_launch_provider.dart';
import 'package:tresor_one/providers/tray_ready_provider.dart';
import 'package:tresor_one/screens/connect_screen.dart';
import 'package:tresor_one/widgets/system_tray_widget.dart';

/// Records every method call dispatched to the `window_manager`
/// platform channel so tests can assert on the order of operations.
/// Mirrors the spy pattern used in silent_launch_control_test.dart.
class _WindowManagerSpy {
  final List<String> calls = [];
  void reset() => calls.clear();
}

/// Test seam: simulates the local-mode "already connected" state that
/// the real [ConnectionNotifier.loadPersisted] reproduces on every
/// local-mode restart (switchToLocal persists the admin password into
/// the config JSON, so loadPersisted reloads it as connected). Mirrors
/// the `_TestConnectionNotifier` pattern in dashboard_screen_test.dart
/// but starts from a connected state and disables network work.
class _TestConnectedLocalConnectionNotifier extends ConnectionNotifier {
  _TestConnectedLocalConnectionNotifier();

  @override
  ConnectionState build() => ConnectionState(
    config: ConnectionConfig(
      host: '127.0.0.1',
      port: 11510,
      useTls: false,
      adminPassword: 'local-test-password',
      isLocalMode: true,
    ),
    token: 'local-test-password',
    isConnected: true,
  );

  @override
  Future<void> loadPersisted() async {
    // No-op: simulate a fully-restored connected state without hitting
    // SharedPreferences or the network. In production, loadPersisted
    // re-reads the admin password from the config JSON.
  }

  @override
  Future<bool> tryReconnect() async => false;
}

/// Test seam: stubs out the local-mode notifier so its fire-and-forget
/// `checkBinary()` call (which touches the filesystem) is a no-op and
/// `start()` can't spawn a real daemon process. Production code uses the
/// real LocalModeNotifier; this subclass is only used to keep the test
/// hermetic.
class _StubLocalModeNotifier extends LocalModeNotifier {
  @override
  LocalModeState build() => const LocalModeState();

  @override
  Future<void> checkBinary() async {}

  @override
  Future<void> start() async {}
}

class _DisconnectedLocalConnectionNotifier
    extends _TestConnectedLocalConnectionNotifier {
  @override
  ConnectionState build() => const ConnectionState(
    config: ConnectionConfig(host: '127.0.0.1', port: 11510, isLocalMode: true),
  );
}

class _GatedBinaryNotifier extends _StubLocalModeNotifier {
  _GatedBinaryNotifier(this.exists);

  final bool exists;
  final entered = Completer<void>();
  final release = Completer<void>();
  int starts = 0;

  @override
  Future<void> checkBinary() async {
    entered.complete();
    await release.future;
    state = state.copyWith(hasBinary: exists);
  }

  @override
  Future<void> start() async {
    starts++;
    state = state.copyWith(isRunning: true);
  }
}

class _StartOutcomeNotifier extends _StubLocalModeNotifier {
  _StartOutcomeNotifier(this.succeeds);
  final bool succeeds;
  int starts = 0;
  int probes = 0;

  @override
  Future<void> checkBinary() async {
    probes++;
    state = state.copyWith(hasBinary: true);
  }

  @override
  Future<void> start() async {
    starts++;
    state = state.copyWith(
      isRunning: succeeds,
      error: succeeds ? null : 'Startup failed',
    );
  }
}

class _RecoverableRemoteNotifier extends ConnectionNotifier {
  int attempts = 0;
  final response = Completer<bool>();

  @override
  ConnectionState build() => ConnectionState.disconnected(
    config: ConnectionConfig.remote(
      endpoint: 'https://daemon.test',
      adminPassword: 'saved-password',
    ),
  );

  void setResuming(bool value) => state = state.copyWith(isResuming: value);

  @override
  Future<bool> tryReconnect() async {
    if (state.isResuming || state.isReconnecting) return false;
    attempts++;
    state = state.copyWith(isReconnecting: true);
    final succeeds = await response.future;
    state = state.copyWith(
      isConnected: succeeds,
      isReconnecting: false,
      token: succeeds ? 'saved-password' : null,
    );
    return succeeds;
  }
}

void main() {
  // window_manager dispatches every method call over this channel.
  const channel = MethodChannel('window_manager');

  late _WindowManagerSpy spy;

  setUp(() {
    spy = _WindowManagerSpy();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('tray_manager'),
          (_) async => null,
        );

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          spy.calls.add(call.method);
          switch (call.method) {
            case 'hide':
            case 'show':
            case 'focus':
            case 'setSkipTaskbar':
            case 'setAsFrameless':
            case 'setPreventClose':
            case 'setIcon':
            case 'setToolTip':
              return null;
            case 'isVisible':
            case 'isMaximized':
            case 'isMinimized':
            case 'isFocused':
              return true;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('tray_manager'), null);
  });

  for (final viaMenu in [false, true]) {
    for (final duringResume in [false, true]) {
      testWidgets(
        'tray recovery without native events menu=$viaMenu resume=$duringResume',
        (tester) async {
          SharedPreferences.setMockInitialValues({'default_tab': 'Aliases'});
          tester.view.physicalSize = const Size(1000, 1400);
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetDevicePixelRatio);
          final notifier = _RecoverableRemoteNotifier();
          final container = ProviderContainer(
            overrides: [
              connectionNotifierProvider.overrideWith(() => notifier),
            ],
          );
          addTearDown(container.dispose);
          final router = GoRouter(
            initialLocation: '/connect',
            routes: [
              GoRoute(
                path: '/connect',
                builder: (_, _) => const ConnectScreen(),
              ),
              GoRoute(
                path: '/aliases',
                builder: (_, _) => const Scaffold(body: Text('Recovered')),
              ),
            ],
          );
          addTearDown(router.dispose);
          await tester.pumpWidget(
            UncontrolledProviderScope(
              container: container,
              child: SystemTrayWidget(
                child: MaterialApp.router(routerConfig: router),
              ),
            ),
          );
          await tester.pump();
          if (duringResume) {
            notifier.setResuming(true);
            await tester.pump();
          }
          // Directly invoke the tray callbacks. The mocked native show/focus
          // calls deliberately emit no WindowListener events.
          final listener =
              tester.state(find.byType(SystemTrayWidget)) as TrayListener;
          if (viaMenu) {
            listener.onTrayMenuItemClick(MenuItem(label: 'Show TresorOne'));
          } else {
            listener.onTrayIconMouseDown();
          }
          await tester.pump();
          expect(spy.calls, containsAll(['show', 'focus', 'setSkipTaskbar']));
          if (duringResume) {
            expect(notifier.attempts, 0);
            notifier.setResuming(false);
            await tester.pump();
          }
          expect(notifier.attempts, 1);
          await tester.pump();
          expect(find.text('Reconnecting…'), findsOneWidget);
          expect(
            tester
                .widget<FilledButton>(
                  find.widgetWithText(FilledButton, 'Start Local Mode'),
                )
                .onPressed,
            isNull,
          );
          listener.onTrayIconMouseDown();
          await tester.pump();
          expect(notifier.attempts, 1);
          notifier.response.complete(true);
          await tester.pumpAndSettle();
          expect(router.routeInformationProvider.value.uri.path, '/aliases');
          expect(find.text('Recovered'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }

  // Pump AppInitializer wrapped in a minimal Material host so the
  // addPostFrameCallback fires. The postFrameCallback then calls
  // appRouter.go('/downstreams') when conn.isConnected is true, but
  // since MaterialApp.router is not mounted the GoRouter has no
  // listeners and the go() call is a no-op.
  Future<void> pumpInitializer(
    WidgetTester tester, {
    required ProviderContainer container,
  }) async {
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: const MaterialApp(
          home: Scaffold(body: AppInitializer(child: SizedBox())),
        ),
      ),
    );
    // Fire the first-frame post-frame callback. pumpAndSettle drains
    // the awaits inside the callback up to the next pending timer.
    await tester.pumpAndSettle();
  }

  testWidgets('parent rebuild does not repeat failed startup initialization', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final local = _StartOutcomeNotifier(false);
    final container = ProviderContainer(
      overrides: [
        connectionNotifierProvider.overrideWith(
          _DisconnectedLocalConnectionNotifier.new,
        ),
        localModeNotifierProvider.overrideWith(() => local),
        trayReadyProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);
    final subscription = container.listen(localModeNotifierProvider, (_, _) {});
    addTearDown(subscription.close);
    Widget host(String label) => UncontrolledProviderScope(
      container: container,
      child: MaterialApp(
        home: Scaffold(
          body: AppInitializer(localModeSupported: true, child: Text(label)),
        ),
      ),
    );
    await tester.pumpWidget(host('first'));
    await tester.pumpAndSettle();
    expect(local.probes, 1);
    expect(local.starts, 1);
    await tester.pumpWidget(host('second'));
    await tester.pumpAndSettle();
    expect(find.text('second'), findsOneWidget);
    expect(local.probes, 1);
    expect(local.starts, 1);
    expect(container.read(localModeNotifierProvider).error, 'Startup failed');
  });

  for (final succeeds in [false, true]) {
    testWidgets(
      'auto-start navigates only for running outcome succeeds=$succeeds',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        appRouter.go('/connect');
        addTearDown(() => appRouter.go('/connect'));
        final local = _StartOutcomeNotifier(succeeds);
        final container = ProviderContainer(
          overrides: [
            connectionNotifierProvider.overrideWith(
              _DisconnectedLocalConnectionNotifier.new,
            ),
            localModeNotifierProvider.overrideWith(() => local),
            trayReadyProvider.overrideWith((ref) => true),
          ],
        );
        addTearDown(container.dispose);
        final subscription = container.listen(
          localModeNotifierProvider,
          (_, _) {},
        );
        addTearDown(subscription.close);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AppInitializer(
                  localModeSupported: true,
                  child: SizedBox(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(local.starts, 1);
        expect(container.read(localModeNotifierProvider).isRunning, succeeds);
        expect(
          appRouter.routeInformationProvider.value.uri.path,
          succeeds ? '/dashboard' : '/connect',
        );
        expect(
          container.read(localModeNotifierProvider).error,
          succeeds ? isNull : 'Startup failed',
        );
      },
    );
  }

  for (final exists in [false, true]) {
    testWidgets('desktop startup waits for binary discovery exists=$exists', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      final local = _GatedBinaryNotifier(exists);
      final container = ProviderContainer(
        overrides: [
          connectionNotifierProvider.overrideWith(
            _DisconnectedLocalConnectionNotifier.new,
          ),
          localModeNotifierProvider.overrideWith(() => local),
          trayReadyProvider.overrideWith((ref) => true),
        ],
      );
      addTearDown(container.dispose);
      final subscription = container.listen(
        localModeNotifierProvider,
        (_, _) {},
      );
      addTearDown(subscription.close);
      try {
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AppInitializer(
                  localModeSupported: true,
                  child: SizedBox(),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(local.entered.isCompleted, isTrue);
        expect(local.starts, 0);
        expect(container.read(localModeNotifierProvider).hasBinary, isFalse);
      } finally {
        local.release.complete();
        await tester.pumpAndSettle();
      }
      expect(local.starts, exists ? 1 : 0);
      expect(container.read(localModeNotifierProvider).hasBinary, exists);
    });
  }

  for (final connected in [false, true]) {
    testWidgets(
      'unsupported initializer avoids local provider connected=$connected',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        var localCreated = 0;
        final container = ProviderContainer(
          overrides: [
            connectionNotifierProvider.overrideWith(
              () => connected
                  ? _TestConnectedLocalConnectionNotifier()
                  : _DisconnectedLocalConnectionNotifier(),
            ),
            localModeNotifierProvider.overrideWith(() {
              localCreated++;
              throw StateError('Local provider must not be initialized');
            }),
            trayReadyProvider.overrideWith((ref) => true),
          ],
        );
        addTearDown(container.dispose);
        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const MaterialApp(
              home: Scaffold(
                body: AppInitializer(
                  localModeSupported: false,
                  child: Text('remote surface'),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(localCreated, 0);
        expect(tester.takeException(), isNull);
        expect(find.text('remote surface'), findsOneWidget);
        expect(
          container.read(connectionNotifierProvider).isConnected,
          connected,
        );
      },
    );
  }

  testWidgets('AppInitializer applies silent-launch hide even when connection '
      'is connected (local-mode restart case)', (tester) async {
    SharedPreferences.setMockInitialValues({'silent_launch_enabled': true});

    final container = ProviderContainer(
      overrides: [
        silentLaunchProvider.overrideWith(
          () => SilentLaunchNotifier.withInitial(true),
        ),
        connectionNotifierProvider.overrideWith(
          () => _TestConnectedLocalConnectionNotifier(),
        ),
        localModeNotifierProvider.overrideWith(_StubLocalModeNotifier.new),
        trayReadyProvider.overrideWith((ref) => true),
      ],
    );
    addTearDown(container.dispose);

    await pumpInitializer(tester, container: container);

    // The whole point of this test: silent launch must run despite
    // the connection being connected. The previous bug placed the
    // silent-launch block after the `conn.isConnected` early return,
    // so local-mode restart (which reloads as connected) skipped it.
    expect(
      spy.calls,
      contains('hide'),
      reason:
          'Silent launch must hide the window on startup; the connected '
          'state must not short-circuit the silent-launch apply block',
    );
    expect(
      spy.calls,
      contains('setSkipTaskbar'),
      reason:
          'After hiding, skip-taskbar must be enabled so the hidden '
          'window does not leave a taskbar entry flicker',
    );
    expect(
      spy.calls.indexOf('hide'),
      lessThan(spy.calls.indexOf('setSkipTaskbar')),
      reason: 'Skip-taskbar must come after hide',
    );
    expect(
      spy.calls,
      isNot(contains('show')),
      reason: 'Startup must not call show() — the window is hidden, not shown',
    );
  });

  testWidgets(
    'AppInitializer does not call windowManager.hide when silent-launch '
    'is disabled',
    (tester) async {
      SharedPreferences.setMockInitialValues({'silent_launch_enabled': false});

      final container = ProviderContainer(
        overrides: [
          silentLaunchProvider.overrideWith(
            () => SilentLaunchNotifier.withInitial(false),
          ),
          connectionNotifierProvider.overrideWith(
            () => _TestConnectedLocalConnectionNotifier(),
          ),
          localModeNotifierProvider.overrideWith(_StubLocalModeNotifier.new),
          trayReadyProvider.overrideWith((ref) => true),
        ],
      );
      addTearDown(container.dispose);

      await tester.pumpWidget(
        UncontrolledProviderScope(
          container: container,
          child: const MaterialApp(
            home: Scaffold(body: AppInitializer(child: SizedBox())),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(
        spy.calls,
        isNot(contains('hide')),
        reason:
            'When silent-launch is disabled, the startup path must not '
            'hide the window — it must remain visible',
      );
      // When silent-launch is disabled, applyWindowState(hide: false)
      // explicitly calls show() + focus() + setSkipTaskbar(false). This
      // is intentional: it guarantees the window is in a known visible
      // state even on platforms where the native runner's first-frame
      // callback had a race. We assert hide is NOT called instead.
    },
  );

  testWidgets('AppInitializer re-shows the window when silent-launch is on but '
      'the tray never becomes ready (no-UI-surface fallback)', (tester) async {
    // Now that the native runner skips the first-frame show entirely
    // when silent-launch is enabled (see main()'s
    // prepareSilentLaunchWindow call), the post-frame
    // `applyWindowState(hide:true)` block is no longer a safety net
    // against an ever-visible window. If the tray flag never flips,
    // `applyWindowState` returns false without hiding — which is the
    // desired behavior on Windows/Linux where the window is already
    // hidden. But if for any reason it fails, we MUST re-show the
    // window rather than strand the user with no UI surface at all.
    //
    // Mirrors the production race by using a short-timeout controller
    // (50 ms vs the real 5 s) and leaving the tray flag at its default
    // `false` value (do NOT override it).
    SharedPreferences.setMockInitialValues({'silent_launch_enabled': true});

    final container = ProviderContainer(
      overrides: [
        silentLaunchProvider.overrideWith(
          () => SilentLaunchNotifier.withInitial(true),
        ),
        connectionNotifierProvider.overrideWith(
          () => _TestConnectedLocalConnectionNotifier(),
        ),
        localModeNotifierProvider.overrideWith(_StubLocalModeNotifier.new),
        windowStateControllerProvider.overrideWith(
          (ref) => WindowStateController(
            ref,
            trayReadyTimeout: const Duration(milliseconds: 50),
          ),
        ),
        // trayReadyProvider intentionally left at default false.
      ],
    );
    addTearDown(container.dispose);

    await pumpInitializer(tester, container: container);

    // The defensive hide() in applyWindowState(hide:true) is skipped
    // because the tray never became ready — that's the whole point of
    // the tray-ready gate (never strand a user with no recovery icon).
    expect(
      spy.calls,
      isNot(contains('hide')),
      reason:
          'Tray never became ready — applyWindowState(hide:true) '
          'must not call windowManager.hide, otherwise the user would '
          'be stranded with a hidden window and no tray icon to recover',
    );

    // The new safety net in AppInitializer must re-show the window so
    // the user has a UI surface.
    expect(
      spy.calls,
      contains('show'),
      reason:
          'When silent-launch is enabled but the tray is not ready, '
          'the window is already hidden by the native runner (pre-'
          'first-frame) — AppInitializer must re-show it so the user '
          'has a recovery surface.',
    );
  });
}
