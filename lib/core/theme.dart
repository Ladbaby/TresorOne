import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'brand_colors.dart';
import 'color_scheme_extension.dart';
import 'fonts.dart';
import 'scheme_variant.dart';
import '../models/theme_props.dart';

// Re-export brand colors so existing imports continue to work.
export 'brand_colors.dart';

/// Light theme built from [ThemeProps].
///
/// [platform] selects the UI font: Windows keeps the Segoe UI it was tuned
/// against, every other platform keeps its own native UI face.
ThemeData lightThemeFor(ThemeProps props, {TargetPlatform? platform}) =>
    _themeFor(props, Brightness.light, platform: platform);

/// Dark theme built from [ThemeProps].
///
/// [platform] selects the UI font; see [lightThemeFor].
ThemeData darkThemeFor(ThemeProps props, {TargetPlatform? platform}) =>
    _themeFor(props, Brightness.dark, platform: platform);

ThemeData _themeFor(
  ThemeProps props,
  Brightness brightness, {
  TargetPlatform? platform,
}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: props.primaryColor != null
        ? Color(props.primaryColor!)
        : defaultThemeSeed,
    brightness: brightness,
    dynamicSchemeVariant: SchemeVariant.fromString(
      props.schemeVariant,
    ).dynamicVariant,
  ).toPureBlack(props.pureBlack);

  return ThemeData(
    brightness: brightness,
    colorScheme: scheme,
    useMaterial3: true,
    // Null on non-Windows platforms, which leaves ThemeData on the platform's
    // own UI font instead of naming one that does not exist there.
    fontFamily: uiFontFamilyFor(platform ?? defaultTargetPlatform),
    // Pin the CJK fallback stack so Han characters always come from the same
    // Simplified Chinese face instead of whatever the system fallback chain
    // picks first (on Windows that mixes Meiryo with Microsoft YaHei).
    fontFamilyFallback: uiFontFamilyFallback,
    floatingActionButtonTheme: _fabThemeFor(scheme),
    pageTransitionsTheme: _sharedPageTransitions,
    appBarTheme: AppBarTheme(
      // Bars paint the themed surface, so the status-bar glyphs above them
      // must contrast with that surface rather than with the OS default.
      // statusBarBrightness is the iOS knob (it inverts the meaning: `dark`
      // means dark glyphs on a light bar); the *IconBrightness fields cover
      // Android. Both are set so iOS matches Android in light and dark mode.
      systemOverlayStyle: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarBrightness: brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
        statusBarIconBrightness: brightness == Brightness.dark
            ? Brightness.light
            : Brightness.dark,
      ),
    ),
  );
}

/// Floating-action-button colours derived from the accent rather than from the
/// scheme's generated container role.
///
/// Material 3 defaults a FAB to `primaryContainer`/`onPrimaryContainer`. Under
/// `DynamicSchemeVariant.vibrant` — which saved settings from older builds
/// still select — that container is `#00FEE5` for the brand teal, so the button
/// rendered as a glowing neon disc. Pairing the accent with `onPrimary`
/// sidesteps the scheme variant: the pair is legible under every variant, and
/// it matches the accent-coloured buttons elsewhere in the app.
FloatingActionButtonThemeData _fabThemeFor(ColorScheme scheme) =>
    FloatingActionButtonThemeData(
      backgroundColor: scheme.primary,
      foregroundColor: scheme.onPrimary,
    );

/// Resolves the active Material 3 accent from the surrounding theme.
extension AccentContext on BuildContext {
  Color get accent => Theme.of(this).colorScheme.primary;

  /// Background color for an accent-tinted surface (a card, chip, etc.).
  ///
  /// The bare [accent] (`colorScheme.primary`) is a bright, saturated seed
  /// color in both light and dark modes, so painting it as a background leaves
  /// dark-mode cards looking like neon stickers on a near-black surface.
  ///
  /// [ColorScheme.primaryContainer] is not a safe substitute either: Material's
  /// dynamic schemes keep a container's *chroma* while pushing it far from the
  /// neutral axis, so `DynamicSchemeVariant.vibrant` — the app default — yields
  /// `#00FEE5`, an eye-searing cyan-green that is unreadable under white text
  /// and looks nothing like the surrounding palette. So instead of trusting a
  /// generated container, blend a low-opacity accent over a neutral surface.
  /// The result is always a muted tint of the user's accent whose contrast
  /// against [onAccentSurface] holds for every variant, in either brightness.
  Color get accentSurface {
    final scheme = Theme.of(this).colorScheme;
    // 6% in light mode / 16% in dark keeps the tint visible while holding
    // text-on-accent contrast at or above WCAG AA (4.5:1) for every
    // [DynamicSchemeVariant], including the saturated `vibrant` default.
    final alpha = scheme.brightness == Brightness.dark ? 0.16 : 0.06;
    return Color.alphaBlend(
      scheme.primary.withValues(alpha: alpha),
      scheme.surfaceContainerHighest,
    );
  }

  /// Foreground (text/icon) color that pairs with [accentSurface].
  ///
  /// The accent itself, which is dark in light mode and light in dark mode —
  /// exactly the foreground a muted tint of that accent needs.
  Color get onAccentSurface => Theme.of(this).colorScheme.primary;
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
