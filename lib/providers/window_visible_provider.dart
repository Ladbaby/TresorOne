import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app may perform foreground work and render animations.
///
/// This is `false` when the desktop window is hidden, minimized, or unfocused,
/// and when a mobile app is not resumed. It is deliberately stricter than a
/// visibility flag: connection health checks and frame-driven animations
/// retain their focus-based gating.
///
/// [SystemTrayWidget] writes this state for native window and app-lifecycle
/// events. It defaults to `true` because the app launches in the foreground;
/// non-desktop platforms update it through the Flutter lifecycle observer.
///
/// Consumed by connection providers and animations to suspend work that
/// requires focus. Tab auto-refresh and Logs use [windowVisibleProvider].
final windowActiveProvider = StateProvider<bool>((ref) => true);

/// Whether the desktop window is shown and not minimized, regardless of focus.
///
/// Native lifecycle events and explicit tray/title-bar hide/show actions update
/// this separately from [windowActiveProvider], so visible, unfocused tabs can
/// keep their data current.
final windowVisibleProvider = StateProvider<bool>((ref) => true);
