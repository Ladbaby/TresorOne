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
    dynamicSchemeVariant: SchemeVariant.fromString(props.schemeVariant)
        .dynamicVariant,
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
    dynamicSchemeVariant: SchemeVariant.fromString(props.schemeVariant)
        .dynamicVariant,
  ).toPureBlack(props.pureBlack),
  useMaterial3: true,
  fontFamily: 'Segoe UI',
  pageTransitionsTheme: _sharedPageTransitions,
);

/// Resolves the active Material 3 accent from the surrounding theme.
extension AccentContext on BuildContext {
  Color get accent => Theme.of(this).colorScheme.primary;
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
