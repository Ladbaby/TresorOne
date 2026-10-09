import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:window_manager/window_manager.dart';

import 'tray_ready_provider.dart';
import 'window_visible_provider.dart';

/// Provider that tracks the user's silent-launch preference.
///
/// Persisted in SharedPreferences under [_prefsKey]. Default is `false`.
/// When enabled, the app starts hidden (window not shown) and runs only
/// in the system tray. Users can later show the window by clicking the
/// tray icon or the "Show TresorOne" tray menu item.
///
/// On startup [loadPersisted] is called from `main.dart`.
final silentLaunchProvider = NotifierProvider<SilentLaunchNotifier, bool>(
  SilentLaunchNotifier.new,
);

class SilentLaunchNotifier extends Notifier<bool> {
  static const String _prefsKey = 'silent_launch_enabled';

  /// Optional pre-loaded value used by `main()` to seed the provider
  /// before `runApp` so the first frame reflects the persisted value.
  final bool _initial;

  SilentLaunchNotifier() : _initial = false;

  /// Construct a notifier that starts from [initial] instead of the
  /// default. Used by `main()` to avoid first-frame flash.
  SilentLaunchNotifier.withInitial(this._initial);

  @override
  bool build() => _initial;

  /// Load persisted preference from SharedPreferences.
  ///
  /// Called once at startup from `main.dart`.
  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    state = prefs.getBool(_prefsKey) ?? false;
  }

  /// Update the preference and persist.
  ///
  /// The state is updated **after** persistence succeeds so an
  /// interrupted toggle can't leave the in-memory state and
  /// SharedPreferences out of sync.
  Future<void> setEnabled(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
    state = value;
  }
}

/// Service that hides / shows the desktop window for silent launch.
///
/// Centralizes the window-state side effect so both the
/// `SilentLaunchControl` settings toggle and the `AppInitializer`
/// startup path go through the same safe code path:
///
/// 1. Every `windowManager.*` call is wrapped in try/catch — a
///    `PlatformException` from the native side (e.g. "Window not found"
///    after a mid-flight route pop) must not bubble out and crash the
///    isolate.
/// 2. Before hiding, we wait until `trayReadyProvider` flips to
///    `true` (≤ [_trayReadyTimeout]). If the tray icon never appears
///    — e.g. because the user toggled silent launch during the brief
///    window before `SystemTrayWidget._initTray()` finishes — we abort
///    the hide and return `false` so the caller can show a snackbar.
///    Otherwise the user would be left with no UI surface at all
///    (no window, no taskbar, no tray icon) and would have to kill
///    the process from Task Manager.
class WindowStateController {
  /// Maximum time to wait for the tray icon before giving up on a
  /// hide operation.
  static const Duration defaultTrayReadyTimeout = Duration(milliseconds: 5000);

  final Ref ref;
  final Duration trayReadyTimeout;

  WindowStateController(this.ref, {Duration? trayReadyTimeout})
    : trayReadyTimeout = trayReadyTimeout ?? defaultTrayReadyTimeout;

  /// Apply the window state for [hide]. Returns `true` when the
  /// requested state was actually applied, `false` when the hide was
  /// aborted (tray not ready in time).
  ///
  /// Safe to call from a button tap — does not throw.
  Future<bool> applyWindowState({required bool hide}) async {
    if (hide) {
      // Never hide the window until we have a tray icon, otherwise the
      // user is left with no UI surface.
      final trayReady = await _waitForTray();
      if (!trayReady) {
        return false;
      }
      final hidden = await _safeCall(
        () => windowManager.hide(),
        'windowManager.hide',
      );
      await _safeCall(
        () => windowManager.setSkipTaskbar(true),
        'windowManager.setSkipTaskbar(true)',
      );
      if (hidden) {
        ref.read(windowVisibleProvider.notifier).state = false;
        ref.read(windowActiveProvider.notifier).state = false;
      }
      return hidden;
    }

    // Showing is always safe — even if the tray isn't ready, the
    // window itself gives the user a UI surface.
    final shown = await _safeCall(
      () => windowManager.show(),
      'windowManager.show',
    );
    var restored = true;
    try {
      if (await windowManager.isMinimized()) {
        restored = await _safeCall(
          () => windowManager.restore(),
          'windowManager.restore',
        );
      }
    } catch (_) {
      restored = false;
    }
    final focused = await _safeCall(
      () => windowManager.focus(),
      'windowManager.focus',
    );
    await _safeCall(
      () => windowManager.setSkipTaskbar(false),
      'windowManager.setSkipTaskbar(false)',
    );
    if (shown && restored) {
      ref.read(windowVisibleProvider.notifier).state = true;
      ref.read(windowActiveProvider.notifier).state = focused;
    }
    return shown && restored;
  }

  Future<bool> _waitForTray() async {
    if (!Platform.isWindows && !Platform.isLinux && !Platform.isMacOS) {
      // Non-desktop — tray is irrelevant, never hide.
      return false;
    }
    if (ref.read(trayReadyProvider)) return true;

    // Listen for the first `true` and resolve the future. Riverpod's
    // `ref.listen` fires immediately for the current value only on
    // state changes, so the initial-check above is required.
    final completer = Completer<bool>();
    final sub = ref.listen<bool>(trayReadyProvider, (prev, next) {
      if (next && !completer.isCompleted) {
        completer.complete(true);
      }
    });
    try {
      return await completer.future.timeout(trayReadyTimeout);
    } on TimeoutException {
      return false;
    } finally {
      sub.close();
    }
  }

  Future<bool> _safeCall(Future<void> Function() fn, String label) async {
    try {
      await fn();
      return true;
    } catch (e, st) {
      // Don't let a PlatformException from the native side crash the
      // isolate. Log so debug builds surface the underlying cause.
      debugPrint('[SilentLaunch] $label failed: $e\n$st');
      return false;
    }
  }
}

final windowStateControllerProvider = Provider<WindowStateController>((ref) {
  return WindowStateController(ref);
});

/// Channel name shared between Dart and the native Windows / Linux runners
/// for first-frame visibility coordination. The handler on the native side
/// gates the unconditional first-frame `Show()` that the upstream
/// `flutter create` template registers (see windows/runner/flutter_window.cpp
/// `OnCreate` and linux/runner/my_application.cc `first_frame_cb`).
const String _windowControlChannelName = 'tresorone/window';

/// Tell the native runner to skip showing the window on the first painted
/// Flutter frame when silent launch is enabled. MUST run BEFORE
/// `runApp()` — once the first frame fires it is too late, the OS has
/// already mapped the window as `WS_VISIBLE`.
///
/// On Windows/Linux the native runner unconditionally shows the window on
/// its first frame; this helper tells it not to (and defensively calls
/// `hide()` so the win32 HWND is `SW_HIDE` even if the flag arrived late).
///
/// On macOS the runner hides the window natively at launch (`orderOut`)
/// and Dart decides visibility later via the existing
/// `WindowStateController.applyWindowState` path; this helper is a no-op
/// there.
///
/// [isWindowsOrLinux] is injectable so unit tests on Linux CI can force
/// the Windows code path without needing platform plugins. The default
/// is `false` because it must be a constant; callers from `main()` must
/// pass `Platform.isWindows || Platform.isLinux` explicitly.
Future<void> prepareSilentLaunchWindow({
  required bool silent,
  bool isWindowsOrLinux = false,
}) async {
  if (!silent) return;
  // macOS: the runner hides the window natively at launch
  // (MainFlutterWindow.awakeFromNib) and Dart's applyWindowState decides
  // visibility. No native flag to set on this platform.
  if (!isWindowsOrLinux) return;
  // Defensive: window_manager's hide is a no-op if the HWND is already
  // hidden, but if the custom-channel invocation below loses a race we
  // still want the window off-screen.
  try {
    await windowManager.hide();
  } catch (e) {
    debugPrint('[SilentLaunch] defensive hide failed: $e');
  }
  try {
    await const MethodChannel(
      _windowControlChannelName,
    ).invokeMethod<bool>('setShowOnFirstFrame', false);
  } catch (e) {
    debugPrint('[SilentLaunch] setShowOnFirstFrame failed: $e');
  }
}
