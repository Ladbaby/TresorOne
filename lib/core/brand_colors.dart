import 'package:flutter/material.dart';

/// Tresor brand colors.
///
/// Reserved for intentionally brand-locked surfaces: the logo and the About
/// page. Everywhere else widgets read [BuildContext.accent] so the user's
/// chosen Material 3 seed drives the rendered color.
///
/// Note that the *default theme seed* is [defaultThemeSeed], which is no longer
/// the brand teal — see that constant for why the two are kept apart.
const Color tresorAccent = Color(0xFF00897B);
const Color tresorAccentLight = Color(0xFF4DB6AC);
const Color tresorAccentDark = Color(0xFF00695C);

/// Seed the Material 3 theme falls back to when the user has not picked a
/// color, and the entry the settings picker lists first.
///
/// Deliberately separate from [tresorAccent]: the brand mark stays teal even
/// though the shipped theme is blue. Folding the two together would repaint the
/// logo whenever the default palette changed.
const Color defaultThemeSeed = Color(0xFF1E88E5);

/// Alternate seed offered alongside [defaultThemeSeed] in the settings picker.
const Color alternateThemeSeed = tresorAccent;
