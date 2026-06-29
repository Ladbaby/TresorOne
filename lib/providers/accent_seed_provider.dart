import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/theme.dart' show tresorAccent;

/// Provider that tracks the user's chosen Material 3 accent seed color.
/// Persisted in SharedPreferences as a 32-bit ARGB integer under
/// [AccentSeedNotifier._prefsKey].
///
/// Default value is [tresorAccent]. When the user picks a different swatch
/// in Settings, [AccentSeedNotifier.setAccent] updates state and writes to
/// disk; the Material 3 theme rebuilds from the new seed.
final accentSeedProvider = NotifierProvider<AccentSeedNotifier, Color>(
  AccentSeedNotifier.new,
);

class AccentSeedNotifier extends Notifier<Color> {
  static const String _prefsKey = 'accent_seed';

  @override
  Color build() => tresorAccent;

  /// Load persisted accent seed from SharedPreferences. Falls back to the
  /// brand teal if the stored value is missing or invalid (defensive against
  /// older app versions or corrupted prefs).
  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getInt(_prefsKey);
    if (raw == null) {
      state = tresorAccent;
      return;
    }
    try {
      state = Color(raw);
    } catch (_) {
      state = tresorAccent;
    }
  }

  /// Update the accent seed and persist to SharedPreferences.
  Future<void> setAccent(Color color) async {
    state = color;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_prefsKey, color.toARGB32());
  }
}
