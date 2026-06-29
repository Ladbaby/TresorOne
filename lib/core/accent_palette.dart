import 'package:flutter/material.dart';

import 'theme.dart' show tresorAccent;

/// Preset accent seeds available in Settings. Each entry pairs a Material 3
/// seed color with a human-readable label. The first entry is the brand
/// default so it shows up selected out of the box.
const List<({Color color, String label})> accentPresets = [
  (color: tresorAccent, label: 'Teal'),
  (color: Color(0xFF1E88E5), label: 'Blue'),
  (color: Color(0xFFFF7299), label: 'Pink'),
  (color: Color(0xFF5E35B1), label: 'Deep Purple'),
];

/// Look up the display label for a preset color, falling back to a hex
/// string for unrecognized values (e.g. legacy persisted seeds).
String accentLabel(Color color) {
  for (final entry in accentPresets) {
    if (entry.color.toARGB32() == color.toARGB32()) return entry.label;
  }
  return '#${color.toARGB32().toRadixString(16).padLeft(8, '0').toUpperCase()}';
}
