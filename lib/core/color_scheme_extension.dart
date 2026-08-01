import 'package:flutter/material.dart';

/// Extension on [ColorScheme] for OLED-optimized pure black dark theme.
///
/// When enabled, all surface-related roles are set to `Colors.black`
/// so that dark-mode displays can take advantage of OLED pixel-off
/// rendering (zero power consumption for black pixels).
extension ColorSchemePureBlack on ColorScheme {
  ColorScheme toPureBlack(bool enabled) {
    if (!enabled) return this;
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
