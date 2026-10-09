import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tresor_one/providers/silent_launch_provider.dart';
import 'package:tresor_one/providers/tray_ready_provider.dart';
import 'package:tresor_one/providers/window_visible_provider.dart';
import 'package:tresor_one/screens/settings/settings_pages.dart';

/// Records every method call dispatched to the `window_manager`
/// platform channel so tests can assert on the order of operations.
class _WindowManagerSpy {
  final List<String> calls = [];
  void reset() => calls.clear();
}

/// Builds a `WindowStateController` with a much shorter tray-ready
/// timeout so the "tray not ready" test doesn't have to wait 1.5s.
WindowStateController _fastController(Ref ref) => WindowStateController(
  ref,
  trayReadyTimeout: const Duration(milliseconds: 50),
);

void main() {
  // window_manager dispatches every method call over this channel.
  const channel = MethodChannel('window_manager');

  late _WindowManagerSpy spy;

  Object? firstError;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    spy = _WindowManagerSpy();

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (MethodCall call) async {
          spy.calls.add(call.method);

          // Mirror the real plugin's expected responses for the methods
          // the silent-launch code path actually invokes.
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

    // Capture the first FlutterError so we can assert the silent
    // launch toggle doesn't surface an uncaught exception when the
    // tray isn't ready.
    firstError = null;
    final previousOnError = FlutterError.onError;
    FlutterError.onError = (details) {
      firstError ??= details.exception;
      previousOnError?.call(details);
    };
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  Widget host(Widget child, {bool trayReady = true}) {
    return ProviderScope(
      overrides: [
        if (!trayReady) trayReadyProvider.overrideWith((ref) => false),
      ],
      child: MaterialApp(home: Scaffold(body: child)),
    );
  }

  group('WindowStateController.applyWindowState', () {
    test(
      'hide=true with tray ready: hides window + sets skip taskbar',
      () async {
        final container = ProviderContainer(
          overrides: [
            trayReadyProvider.overrideWith((ref) => true),
            windowStateControllerProvider.overrideWith(
              (ref) => _fastController(ref),
            ),
          ],
        );
        addTearDown(container.dispose);

        final ok = await container
            .read(windowStateControllerProvider)
            .applyWindowState(hide: true);

        expect(ok, isTrue);
        expect(container.read(windowVisibleProvider), isFalse);
        expect(spy.calls, contains('hide'));
        expect(spy.calls, contains('setSkipTaskbar'));

        // Skip taskbar must be called AFTER hide so the user doesn't
        // briefly see a hidden-window taskbar entry flicker.
        expect(
          spy.calls.indexOf('hide'),
          lessThan(spy.calls.indexOf('setSkipTaskbar')),
        );
      },
    );

    test('hide=true with tray not ready: aborts, returns false, '
        'does not call windowManager.hide', () async {
      final container = ProviderContainer(
        overrides: [
          windowStateControllerProvider.overrideWith(
            (ref) => _fastController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Don't mark the tray as ready. The controller should time out
      // and return false without ever calling hide().
      final ok = await container
          .read(windowStateControllerProvider)
          .applyWindowState(hide: true);

      expect(ok, isFalse);
      expect(
        spy.calls.contains('hide'),
        isFalse,
        reason: 'hide() must not be called when tray never becomes ready',
      );
    });

    test('hide=false: shows window + focuses + clears skip taskbar', () async {
      final container = ProviderContainer(
        overrides: [
          windowStateControllerProvider.overrideWith(
            (ref) => _fastController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);

      container.read(windowVisibleProvider.notifier).state = false;
      final ok = await container
          .read(windowStateControllerProvider)
          .applyWindowState(hide: false);

      expect(ok, isTrue);
      expect(container.read(windowVisibleProvider), isTrue);
      expect(spy.calls, contains('restore'));
      expect(spy.calls, contains('show'));
      expect(spy.calls, contains('focus'));
      expect(spy.calls, contains('setSkipTaskbar'));
    });

    test('does not throw when the platform channel returns an error '
        'for windowManager.hide', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (MethodCall call) async {
            if (call.method == 'hide') {
              throw PlatformException(code: 'destroyed', message: 'not found');
            }
            spy.calls.add(call.method);
            return null;
          });

      final container = ProviderContainer(
        overrides: [
          trayReadyProvider.overrideWith((ref) => true),
          windowStateControllerProvider.overrideWith(
            (ref) => _fastController(ref),
          ),
        ],
      );
      addTearDown(container.dispose);

      // Should resolve cleanly despite the channel throwing.
      final ok = await container
          .read(windowStateControllerProvider)
          .applyWindowState(hide: true);

      expect(ok, isFalse);
      expect(container.read(windowVisibleProvider), isTrue);
    });

    test('failed show leaves hidden window invisible', () async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'show') {
              throw PlatformException(code: 'destroyed');
            }
            if (call.method == 'isMinimized') return false;
            return null;
          });
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(windowVisibleProvider.notifier).state = false;
      expect(
        await container
            .read(windowStateControllerProvider)
            .applyWindowState(hide: false),
        isFalse,
      );
      expect(container.read(windowVisibleProvider), isFalse);
    });
  });

  group('SilentLaunchNotifier', () {
    test('setEnabled persists then updates state', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      await container.read(silentLaunchProvider.notifier).setEnabled(true);

      expect(container.read(silentLaunchProvider), isTrue);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getBool('silent_launch_enabled'), isTrue);
    });
  });

  group('SilentLaunchControl widget', () {
    testWidgets('renders a switch bound to silentLaunchProvider', (
      tester,
    ) async {
      await tester.pumpWidget(host(const SilentLaunchControl()));
      await tester.pumpAndSettle();

      expect(find.byType(Switch), findsOneWidget);
      expect(find.text('Silent Launch'), findsOneWidget);
    });

    testWidgets('toggling the switch only persists the preference and '
        'does not call any windowManager methods', (tester) async {
      await tester.pumpWidget(host(const SilentLaunchControl()));
      await tester.pumpAndSettle();

      final callsBefore = List<String>.of(spy.calls);

      await tester.tap(find.byType(Switch));
      // Let setEnabled + snackbar settle.
      await tester.pumpAndSettle();

      final container = ProviderScope.containerOf(
        tester.element(find.byType(SilentLaunchControl)),
      );
      expect(container.read(silentLaunchProvider), isTrue);

      // No FlutterError should have surfaced.
      expect(
        firstError,
        isNull,
        reason: 'Toggling silent launch must not raise a Flutter error',
      );

      // Critical assertion: toggling the switch from the settings UI
      // must NOT touch the Win32 HWND. The window is hidden on the
      // next app launch instead, so the user keeps their UI surface
      // and doesn't perceive a crash.
      final newCalls = spy.calls.skip(callsBefore.length).toList();
      expect(
        newCalls,
        isEmpty,
        reason:
            'SilentLaunchControl must not call windowManager from a '
            'button tap — the window hides on next app launch instead',
      );

      // The user gets a confirmation snackbar.
      expect(find.textContaining('next start'), findsOneWidget);
    });
  });
}
