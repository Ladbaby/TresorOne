import 'package:flutter/material.dart';

/// Tresor brand color (deep teal/cyan accent)
const Color tresorAccent = Color(0xFF00897B);
const Color tresorAccentLight = Color(0xFF4DB6AC);
const Color tresorAccentDark = Color(0xFF00695C);

/// Light theme with Tresor branding
ThemeData lightTheme = ThemeData(
  brightness: Brightness.light,
  colorScheme: ColorScheme.fromSeed(
    seedColor: tresorAccent,
    brightness: Brightness.light,
  ),
  useMaterial3: true,
  fontFamily: 'Segoe UI',
);

/// Dark theme with Tresor branding
ThemeData darkTheme = ThemeData(
  brightness: Brightness.dark,
  colorScheme: ColorScheme.fromSeed(
    seedColor: tresorAccent,
    brightness: Brightness.dark,
  ),
  useMaterial3: true,
  fontFamily: 'Segoe UI',
);
