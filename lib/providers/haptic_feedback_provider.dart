import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../utils/haptic_feedback.dart' show enableHapticFeedback;

/// Provider that tracks the user's haptic-feedback preference.
///
/// Persisted in SharedPreferences under [_prefsKey]. Default is `false`,
/// matching the PiliPlus reference implementation — users opt in via
/// Settings → Haptic Feedback.
///
/// On startup [loadPersisted] is called from `AppInitializer` so the
/// module-level [enableHapticFeedback] mirror is populated before the
/// first `feedBack()` call fires.
final hapticFeedbackProvider = NotifierProvider<HapticFeedbackNotifier, bool>(
  HapticFeedbackNotifier.new,
);

class HapticFeedbackNotifier extends Notifier<bool> {
  static const String _prefsKey = 'haptic_feedback_enabled';

  @override
  bool build() => false;

  /// Load persisted preference from SharedPreferences.
  ///
  /// Called once at startup from [AppInitializer.build] in `main.dart`,
  /// alongside `themeModeProvider.loadPersisted` and
  /// `accentSeedProvider.loadPersisted`.
  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_prefsKey) ?? false;
    state = value;
    enableHapticFeedback = value;
  }

  /// Update the preference and persist. Keeps the module-level mirror in
  /// sync so non-widget callers observe the new value immediately.
  Future<void> setEnabled(bool value) async {
    state = value;
    enableHapticFeedback = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);
  }
}
