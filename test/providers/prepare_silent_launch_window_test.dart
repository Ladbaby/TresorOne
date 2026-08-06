import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/providers/silent_launch_provider.dart';

/// Records every method call dispatched to each platform channel so the
/// test can assert which side-effects actually fired. Mirrors the spy
/// pattern used in `silent_launch_control_test.dart` and
/// `app_initializer_silent_launch_test.dart`.
class _ChannelSpy {
  final List<String> calls = [];
  final List<Object?> arguments = [];
  void reset() {
    calls.clear();
    arguments.clear();
  }
}

void main() {
  // window_manager dispatches every method call over this channel.
  const wmChannel = MethodChannel('window_manager');

  // The custom channel the native runner exposes for first-frame
  // visibility gating (see flutter_window.cpp / my_application.cc).
  const windowControlChannel = MethodChannel('tresorone/window');

  late _ChannelSpy wmSpy;
  late _ChannelSpy customSpy;
  // Stash the most-recent setShowOnFirstFrame argument on the custom
  // channel so the happy-path test can assert its exact value.
  Object? lastCustomArg;

  setUpAll(() {
    TestWidgetsFlutterBinding.ensureInitialized();
  });

  setUp(() {
    wmSpy = _ChannelSpy();
    customSpy = _ChannelSpy();
    lastCustomArg = null;

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(wmChannel, (MethodCall call) async {
          wmSpy.calls.add(call.method);
          wmSpy.arguments.add(call.arguments);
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

    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(windowControlChannel, (
          MethodCall call,
        ) async {
          customSpy.calls.add(call.method);
          customSpy.arguments.add(call.arguments);
          if (call.method == 'setShowOnFirstFrame') {
            lastCustomArg = call.arguments;
            return true;
          }
          return null;
        });
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(wmChannel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(windowControlChannel, null);
  });

  group('prepareSilentLaunchWindow', () {
    test('silent=false on Windows/Linux: no platform calls', () async {
      await prepareSilentLaunchWindow(silent: false, isWindowsOrLinux: true);

      expect(
        wmSpy.calls,
        isEmpty,
        reason: 'Silent launch disabled — no window hide required',
      );
      expect(
        customSpy.calls,
        isEmpty,
        reason:
            'Silent launch disabled — native runner should keep its '
            'default first-frame show behavior',
      );
    });

    test(
      'silent=true on macOS (isWindowsOrLinux=false): no platform calls',
      () async {
        await prepareSilentLaunchWindow(silent: true, isWindowsOrLinux: false);

        expect(
          wmSpy.calls,
          isEmpty,
          reason:
              'macOS hides the window natively in MainFlutterWindow.swift '
              'and Dart decides visibility later — no native flag to set',
        );
        expect(
          customSpy.calls,
          isEmpty,
          reason: 'No custom channel exists on macOS — must not call it',
        );
      },
    );

    test(
      'silent=true on Windows/Linux: defensive hide + setShowOnFirstFrame(false)',
      () async {
        await prepareSilentLaunchWindow(silent: true, isWindowsOrLinux: true);

        expect(
          wmSpy.calls,
          contains('hide'),
          reason:
              'Defensive hide must run so the HWND is SW_HIDE even if the '
              'native flag lost a race',
        );
        expect(
          customSpy.calls,
          contains('setShowOnFirstFrame'),
          reason:
              'Native runner must be told to skip its unconditional '
              'first-frame Show()',
        );
        expect(
          lastCustomArg,
          isFalse,
          reason:
              'setShowOnFirstFrame must be invoked with the bool false so '
              'the runner skips Show()',
        );
      },
    );

    test('silent=true on Windows/Linux: PlatformException on the custom '
        'channel does not throw; window_manager.hide still runs', () async {
      // Swap in a failing handler for the custom channel. The window_manager
      // handler is left untouched so the defensive hide should still fire.
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(windowControlChannel, (
            MethodCall call,
          ) async {
            if (call.method == 'setShowOnFirstFrame') {
              throw PlatformException(
                code: 'not_registered',
                message: 'simulated failure (test only)',
              );
            }
            return null;
          });

      // Must not throw — the helper is called from main() and a failure
      // here must never crash the isolate. We log via debugPrint and
      // continue; main()'s post-frame applyWindowState(hide:true) still
      // hides the window ~1 frame later (which is the old visible-flash
      // bug, but at least no crash and no stranded user).
      await expectLater(
        () => prepareSilentLaunchWindow(silent: true, isWindowsOrLinux: true),
        returnsNormally,
      );

      expect(
        wmSpy.calls,
        contains('hide'),
        reason:
            'window_manager.hide runs BEFORE the custom-channel call, so '
            'it must still have fired even when the channel threw',
      );
    });
  });
}
