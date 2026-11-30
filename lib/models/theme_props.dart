import 'package:flutter/material.dart';

import 'package:json_annotation/json_annotation.dart';

part 'theme_props.g.dart';

/// Unified theme settings model
///
/// Replaces the two separate providers (`themeModeProvider` and
/// `accentSeedProvider`) with a single serializable state object.
@JsonSerializable()
class ThemeProps {
  /// Active theme mode (light, dark, or system).
  final ThemeMode themeMode;

  /// Custom seed color (nullable — `null` means use brand default).
  /// Stored as ARGB32 integer.
  final int? primaryColor;

  /// Saved custom colors the user has added.
  final List<int> primaryColors;

  /// Material 3 dynamic scheme variant name
  /// (e.g., `'tonal_spot'`, `'neutral'`, `'vibrant'`).
  ///
  /// `tonal_spot` is the Material 3 default and keeps container roles
  /// desaturated; `vibrant` pushes them far off the neutral axis, which is how
  /// the seed teal turned into a neon `#00FEE5` surface.
  @JsonKey(defaultValue: 'tonal_spot')
  final String schemeVariant;

  /// OLED-optimized pure black dark theme.
  final bool pureBlack;

  /// Text scale factor (0.8–1.4).
  final double textScaleFactor;

  const ThemeProps({
    this.themeMode = ThemeMode.system,
    this.primaryColor,
    this.primaryColors = const [],
    this.schemeVariant = 'tonal_spot',
    this.pureBlack = false,
    this.textScaleFactor = 1.0,
  });

  /// Default instance — brand teal seed, tonal-spot scheme, system theme.
  factory ThemeProps.defaults() {
    return const ThemeProps(
      themeMode: ThemeMode.system,
      primaryColors: [0xFF00897B],
      schemeVariant: 'tonal_spot',
      pureBlack: false,
      textScaleFactor: 1.0,
    );
  }

  factory ThemeProps.fromJson(Map<String, dynamic> json) =>
      _$ThemePropsFromJson(json);

  Map<String, dynamic> toJson() => _$ThemePropsToJson(this);

  /// Create a modified copy. Null fields retain original values.
  ThemeProps copyWith({
    ThemeMode? themeMode,
    int? primaryColor,
    List<int>? primaryColors,
    String? schemeVariant,
    bool? pureBlack,
    double? textScaleFactor,
  }) {
    return ThemeProps(
      themeMode: themeMode ?? this.themeMode,
      primaryColor: primaryColor ?? this.primaryColor,
      primaryColors: primaryColors ?? this.primaryColors,
      schemeVariant: schemeVariant ?? this.schemeVariant,
      pureBlack: pureBlack ?? this.pureBlack,
      textScaleFactor: textScaleFactor ?? this.textScaleFactor,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is ThemeProps &&
        other.themeMode == themeMode &&
        other.primaryColor == primaryColor &&
        other.primaryColors == primaryColors &&
        other.schemeVariant == schemeVariant &&
        other.pureBlack == pureBlack &&
        other.textScaleFactor == textScaleFactor;
  }

  @override
  int get hashCode => Object.hash(
    themeMode,
    primaryColor,
    primaryColors,
    schemeVariant,
    pureBlack,
    textScaleFactor,
  );
}
