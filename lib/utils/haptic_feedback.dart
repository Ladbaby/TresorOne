import 'package:flutter/services.dart' show HapticFeedback;

/// Module-level mirror of the haptic-feedback preference.
///
/// Kept in sync by [HapticFeedbackNotifier] (see
/// `lib/providers/haptic_feedback_provider.dart`). Storing the value here
/// lets non-widget code (snackbar helpers, service callbacks) trigger a
/// haptic without needing a `WidgetRef`. The Settings toggle updates this
/// variable immediately when the user changes the preference.
bool enableHapticFeedback = false;

/// Trigger a light haptic impact when the user has opted in via Settings.
///
/// Modeled after the PiliPlus helper (`lib/utils/feed_back.dart`):
///   - Reads the module-level `enableHapticFeedback` flag.
///   - Calls [HapticFeedback.lightImpact] when enabled.
///   - No-op on platforms that don't support haptics (desktop, web).
///
/// The returned `Future` from `HapticFeedback.lightImpact` is intentionally
/// not awaited — callers should stay fire-and-forget.
void feedBack() {
  if (!enableHapticFeedback) return;
  HapticFeedback.lightImpact();
}
