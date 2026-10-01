import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the app may perform foreground work and render animations.
///
/// This is `false` when the desktop window is hidden, minimized, or unfocused,
/// and when a mobile app is not resumed. It is deliberately stricter than a
/// visibility flag: an unfocused desktop client has no user observing it, so
/// background polling, SSE updates, and frame-driven animations should pause.
///
/// [SystemTrayWidget] writes this state for native window and app-lifecycle
/// events. It defaults to `true` because the app launches in the foreground;
/// non-desktop platforms update it through the Flutter lifecycle observer.
///
/// Consumed by the dashboard, connection, and log providers to suspend work
/// that is only useful while the user is actively viewing TresorOne.
final windowActiveProvider = StateProvider<bool>((ref) => true);
