import 'package:flutter/material.dart';

/// Maps Material 3 [DynamicSchemeVariant] options to human-readable labels
/// and JSON-serializable strings.
///
/// Available variants: tonalSpot, fidelity, monochrome, neutral, vibrant,
/// expressive, content, rainbow, fruitSalad.
///
/// We expose a curated subset suitable for desktop theming.
enum SchemeVariant {
  tonalSpot('Tonal Spot'),
  neutral('Neutral'),
  vibrant('Vibrant'),
  expressive('Expressive'),
  content('Content'),
  rainbow('Rainbow'),
  fruitSalad('Fruit Salad');

  final String label;
  const SchemeVariant(this.label);

  /// Look up by enum name (lowercase). Falls back to [vibrant].
  static SchemeVariant fromString(String name) =>
      _byName[name] ?? vibrant;

  /// The corresponding Flutter [DynamicSchemeVariant].
  DynamicSchemeVariant get dynamicVariant => _variantMap[this]!;

  static const Map<SchemeVariant, DynamicSchemeVariant> _variantMap = {
    tonalSpot: DynamicSchemeVariant.tonalSpot,
    neutral: DynamicSchemeVariant.neutral,
    vibrant: DynamicSchemeVariant.vibrant,
    expressive: DynamicSchemeVariant.expressive,
    content: DynamicSchemeVariant.content,
    rainbow: DynamicSchemeVariant.rainbow,
    fruitSalad: DynamicSchemeVariant.fruitSalad,
  };

  static const Map<String, SchemeVariant> _byName = {
    'tonal_spot': tonalSpot,
    'neutral': neutral,
    'vibrant': vibrant,
    'expressive': expressive,
    'content': content,
    'rainbow': rainbow,
    'fruit_salad': fruitSalad,
  };

  /// Serialize to JSON string (the enum name).
  String toJson() => name;

  /// All variants presented to the user (in a sensible order).
  static const List<SchemeVariant> displayOrder = [
    tonalSpot,
    neutral,
    vibrant,
    expressive,
    content,
    rainbow,
    fruitSalad,
  ];
}
