import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the desktop window is currently visible on screen.
///
/// window_manager 0.5.1 emits no hide/show events, so this is written at the
/// exact call sites that change visibility: [SystemTrayWidget] (window
/// close/minimize/restore) and
/// [WindowStateController.applyWindowState] (silent-launch hide/show, tray
/// restore). SystemTrayWidget also does a one-time `isVisible()` sync on init
/// to cover a window that was hidden before first frame. Defaults to `true`:
/// the app launches with a visible window, and on non-desktop platforms
/// (mobile / web) there is no tray and the window is always "visible", so
/// background auto-refresh should not be suppressed.
///
/// Consumed by the Dashboard stats auto-refresh and by the connection / log
/// providers to pause periodic polling and the SSE log stream while the app is
/// hidden in the system tray or minimized.
final windowVisibleProvider = StateProvider<bool>((ref) => true);
