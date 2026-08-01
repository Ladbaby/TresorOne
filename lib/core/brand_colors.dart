import 'package:flutter/material.dart';

/// Tresor brand colors.
///
/// Reserved for intentionally brand-locked surfaces: the logo, the About
/// page, and the seed entry in the accent picker. Everywhere else,
/// widgets read [BuildContext.accent] so the user's chosen Material 3 seed
/// drives the rendered color.
const Color tresorAccent = Color(0xFF00897B);
const Color tresorAccentLight = Color(0xFF4DB6AC);
const Color tresorAccentDark = Color(0xFF00695C);
