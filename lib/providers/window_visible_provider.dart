import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the desktop window is currently visible on screen.
///
/// Updated by [SystemTrayWidget] via the window_manager `onWindowHide` /
/// `onWindowShow` listeners. Defaults to `true`: the app launches with a
/// visible window, and on non-desktop platforms (mobile / web) there is no
/// tray and the window is always "visible", so background auto-refresh should
/// not be suppressed.
///
/// Consumed by the Dashboard stats auto-refresh to pause periodic polling
/// while the app is hidden in the system tray.
final windowVisibleProvider = StateProvider<bool>((ref) => true);
