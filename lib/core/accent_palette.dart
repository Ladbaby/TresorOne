import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';
import 'brand_colors.dart';

/// A selectable accent seed.
///
/// Carries an enum-ish [id] rather than a display label: the label is
/// localized, so it is resolved at render time via [accentLabelOf]. The first
/// entry in [accentPresets] is the shipped default and therefore renders
/// selected out of the box.
class AccentPreset {
  /// Stable identifier, also the key used to look the label up in the ARBs.
  final String id;
  final Color color;

  const AccentPreset(this.id, this.color);
}

/// Preset accent seeds available in Settings.
///
/// Custom colors are intentionally not offered — the picker would let users
/// dial in any hue, which defeats the curation goal.
const List<AccentPreset> accentPresets = [
  AccentPreset('blue', defaultThemeSeed),
  AccentPreset('green', alternateThemeSeed),
];

/// Localized label for [preset].
String accentLabelOf(AppLocalizations l10n, AccentPreset preset) =>
    switch (preset.id) {
      'blue' => l10n.settingsAccentBlue,
      // `accentPresets` only ever holds the two above; the fallback keeps a
      // future third entry from rendering blank until it gets a label.
      _ => l10n.settingsAccentGreen,
    };

/// Look up the display label for a preset color, falling back to a hex
/// string for unrecognized values (e.g. legacy persisted seeds).
String accentLabel(AppLocalizations l10n, Color color) {
  for (final preset in accentPresets) {
    if (preset.color.toARGB32() == color.toARGB32()) {
      return accentLabelOf(l10n, preset);
    }
  }
  return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
}
