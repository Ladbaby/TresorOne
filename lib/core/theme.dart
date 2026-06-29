import 'package:flutter/material.dart';

/// Tresor brand color (deep teal/cyan accent).
///
/// Reserved for intentionally brand-locked surfaces: the logo, the About
/// page, and the seed entry in the accent picker. Everywhere else,
/// widgets read [BuildContext.accent] so the user's chosen Material 3 seed
/// drives the rendered color.
const Color tresorAccent = Color(0xFF00897B);
const Color tresorAccentLight = Color(0xFF4DB6AC);
const Color tresorAccentDark = Color(0xFF00695C);

/// Light theme built from a user-chosen accent [seed]. The same seed feeds
/// both light and dark so the scheme stays in sync across brightness modes.
ThemeData lightThemeFor(Color seed) => ThemeData(
  brightness: Brightness.light,
  colorScheme: ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.light,
  ),
  useMaterial3: true,
  fontFamily: 'Segoe UI',
);

/// Dark theme built from a user-chosen accent [seed].
ThemeData darkThemeFor(Color seed) => ThemeData(
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(
    seedColor: seed,
    brightness: Brightness.dark,
  ),
  useMaterial3: true,
  fontFamily: 'Segoe UI',
);

/// Resolves the active Material 3 accent from the surrounding theme.
///
/// Mirrors PiliPlus's `Theme.of(context).colorScheme.primary` pattern —
/// widgets should prefer this over the static [tresorAccent] constant so the
/// user's chosen accent propagates everywhere.
extension AccentContext on BuildContext {
  Color get accent => Theme.of(this).colorScheme.primary;
}
