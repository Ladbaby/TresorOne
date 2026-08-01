import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/brand_colors.dart';
import '../models/theme_props.dart';

/// Unified theme settings provider replacing the separate
/// `themeModeProvider` and `accentSeedProvider`.
///
/// Persists as JSON under SharedPreferences key [ThemeSettingsNotifier._prefsKey].
/// On first load, migrates legacy keys (`theme_mode`, `accent_seed`) if present.
final themeSettingsProvider = NotifierProvider<ThemeSettingsNotifier, ThemeProps>(
  ThemeSettingsNotifier.new,
);

class ThemeSettingsNotifier extends Notifier<ThemeProps> {
  static const String _prefsKey = 'theme_settings';
  static const String _legacyModeKey = 'theme_mode';
  static const String _legacySeedKey = 'accent_seed';

  @override
  ThemeProps build() => ThemeProps.defaults();

  /// Load persisted settings from SharedPreferences.
  ///
  /// If the new key is absent, attempts to migrate legacy keys
  /// (`theme_mode`, `accent_seed`) and persists the merged result.
  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();

    // Try new format first
    final jsonStr = prefs.getString(_prefsKey);
    if (jsonStr != null) {
      try {
        state = ThemeProps.fromJson(
          jsonDecode(jsonStr) as Map<String, dynamic>,
        );
        return;
      } catch (_) {
        // Corrupted JSON — fall through to migration
      }
    }

    // Migrate from legacy keys
    final legacyMode = prefs.getString(_legacyModeKey);
    final legacySeed = prefs.getInt(_legacySeedKey);

    final mode = _parseThemeMode(legacyMode);
    final seed = legacySeed;
    final savedColors = seed != null ? [seed] : <int>[tresorAccent.toARGB32()];

    state = ThemeProps(
      themeMode: mode,
      primaryColor: seed,
      primaryColors: savedColors,
      schemeVariant: 'vibrant',
      pureBlack: false,
      textScaleFactor: 1.0,
    );

    await persist();

    // Clean up legacy keys
    if (legacyMode != null) await prefs.remove(_legacyModeKey);
    if (legacySeed != null) await prefs.remove(_legacySeedKey);
  }

  /// Persist current settings to SharedPreferences.
  Future<void> persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_prefsKey, jsonEncode(state.toJson()));
  }

  /// Update theme mode and persist.
  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    await persist();
  }

  /// Update primary seed color and persist.
  Future<void> setPrimaryColor(int? color) async {
    state = state.copyWith(primaryColor: color);
    await persist();
  }

  /// Update scheme variant and persist.
  Future<void> setSchemeVariant(String variant) async {
    state = state.copyWith(schemeVariant: variant);
    await persist();
  }

  /// Toggle pure black mode and persist.
  Future<void> setPureBlack(bool value) async {
    state = state.copyWith(pureBlack: value);
    await persist();
  }

  /// Update text scale factor and persist.
  Future<void> setTextScaleFactor(double value) async {
    state = state.copyWith(textScaleFactor: value.clamp(0.8, 1.4));
    await persist();
  }

  /// Add a custom color to saved list and persist.
  Future<void> addSavedColor(int color) async {
    if (state.primaryColors.contains(color)) return;
    state = state.copyWith(
      primaryColors: List.of(state.primaryColors)..add(color),
    );
    await persist();
  }

  /// Remove a custom color from saved list and persist.
  /// If the removed color was the active seed, reset to brand default.
  Future<void> removeSavedColor(int color) async {
    final newColors = List<int>.from(state.primaryColors)
      ..remove(color);
    int? newSeed = state.primaryColor;
    if (state.primaryColor == color) {
      newSeed = newColors.contains(tresorAccent.toARGB32())
          ? tresorAccent.toARGB32()
          : null;
    }
    state = state.copyWith(
      primaryColors: newColors,
      primaryColor: newSeed,
    );
    await persist();
  }

  /// Select a saved color as the active seed and persist.
  Future<void> selectSavedColor(int color) async {
    state = state.copyWith(primaryColor: color);
    await persist();
  }

  ThemeMode _parseThemeMode(String? value) {
    if (value == null) return ThemeMode.system;
    switch (value) {
      case 'light':
        return ThemeMode.light;
      case 'dark':
        return ThemeMode.dark;
      default:
        return ThemeMode.system;
    }
  }
}
