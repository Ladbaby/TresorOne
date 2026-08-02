import 'package:flutter/material.dart';

import 'brand_colors.dart';
import 'color_scheme_extension.dart';
import 'scheme_variant.dart';
import '../models/theme_props.dart';

// Re-export brand colors so existing imports continue to work.
export 'brand_colors.dart';

/// Light theme built from [ThemeProps].
ThemeData lightThemeFor(ThemeProps props) => ThemeData(
  brightness: Brightness.light,
  colorScheme: ColorScheme.fromSeed(
    seedColor: props.primaryColor != null
        ? Color(props.primaryColor!)
        : tresorAccent,
    brightness: Brightness.light,
    dynamicSchemeVariant: SchemeVariant.fromString(
      props.schemeVariant,
    ).dynamicVariant,
  ).toPureBlack(props.pureBlack),
  useMaterial3: true,
  fontFamily: 'Segoe UI',
  pageTransitionsTheme: _sharedPageTransitions,
);

/// Dark theme built from [ThemeProps].
ThemeData darkThemeFor(ThemeProps props) => ThemeData(
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(
    seedColor: props.primaryColor != null
        ? Color(props.primaryColor!)
        : tresorAccent,
    brightness: Brightness.dark,
    dynamicSchemeVariant: SchemeVariant.fromString(
      props.schemeVariant,
    ).dynamicVariant,
  ).toPureBlack(props.pureBlack),
  useMaterial3: true,
  fontFamily: 'Segoe UI',
  pageTransitionsTheme: _sharedPageTransitions,
);

/// Resolves the active Material 3 accent from the surrounding theme.
extension AccentContext on BuildContext {
  Color get accent => Theme.of(this).colorScheme.primary;

  /// Background color for an accent-tinted surface (a card, chip, etc.).
  ///
  /// The bare [accent] (`colorScheme.primary`) is a bright, saturated
  /// seed color in both light and dark modes, so painting it as a
  /// background leaves dark-mode cards looking like neon stickers on a
  /// near-black surface — washed-out and unreadable. Material 3 solves
  /// this with [ColorScheme.primaryContainer], which the framework
  /// generates as a darker, desaturated tint of the same seed so the
  /// surface stays tonally consistent with the user's accent in either
  /// brightness. The matching [onAccentSurface] foreground is the
  /// light variant of the seed used for text on top of it.
  Color get accentSurface => Theme.of(this).colorScheme.primaryContainer;

  /// Foreground (text/icon) color that pairs with [accentSurface].
  Color get onAccentSurface => Theme.of(this).colorScheme.onPrimaryContainer;
}

const PageTransitionsTheme _sharedPageTransitions = PageTransitionsTheme(
  builders: <TargetPlatform, PageTransitionsBuilder>{
    TargetPlatform.android: FadeUpwardsPageTransitionsBuilder(),
    TargetPlatform.iOS: FadeUpwardsPageTransitionsBuilder(),
    TargetPlatform.macOS: FadeUpwardsPageTransitionsBuilder(),
    TargetPlatform.windows: FadeUpwardsPageTransitionsBuilder(),
    TargetPlatform.linux: FadeUpwardsPageTransitionsBuilder(),
    TargetPlatform.fuchsia: FadeUpwardsPageTransitionsBuilder(),
  },
);
