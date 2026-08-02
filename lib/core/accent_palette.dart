import 'package:flutter/material.dart';

import 'brand_colors.dart';

/// Preset accent seeds available in Settings. Each entry pairs a Material 3
/// seed color with a human-readable label. The first entry is the brand
/// default (rendered as "Auto" in the UI) so it shows up selected out of
/// the box. Custom colors are intentionally not offered — the picker
/// would let users dial in any hue, which defeats the curation goal.
const List<({Color color, String label})> accentPresets = [
  (color: tresorAccent, label: 'Auto'),
  (color: Color(0xFF1E88E5), label: 'Blue'),
];

/// Look up the display label for a preset color, falling back to a hex
/// string for unrecognized values (e.g. legacy persisted seeds).
String accentLabel(Color color) {
  for (final entry in accentPresets) {
    if (entry.color.toARGB32() == color.toARGB32()) return entry.label;
  }
  return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
}
