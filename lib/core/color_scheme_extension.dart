import 'package:flutter/material.dart';

/// Extension on [ColorScheme] for OLED-optimized pure black dark theme.
///
/// When enabled, all surface-related roles are set to `Colors.black`
/// so that dark-mode displays can take advantage of OLED pixel-off
/// rendering (zero power consumption for black pixels).
///
/// Pure Black Mode is intentionally a dark-mode-only feature. Toggling it
/// while the active theme is light (or while the OS is in light mode under
/// ThemeMode.system) has no visual effect — the light scheme is returned
/// unchanged. The user's preference is still persisted, so it takes effect
/// the moment they switch back to a dark theme.
extension ColorSchemePureBlack on ColorScheme {
  ColorScheme toPureBlack(bool enabled) {
    if (!enabled || brightness != Brightness.dark) return this;
    return copyWith(
      surface: Colors.black,
      surfaceDim: Colors.black,
      surfaceBright: Colors.black,
      surfaceContainerLowest: Colors.black,
      surfaceContainerLow: Colors.black,
      surfaceContainer: Colors.black,
      surfaceContainerHigh: Colors.black,
      surfaceContainerHighest: Colors.black,
      inverseSurface: Colors.white,
    );
  }
}
