import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the Dashboard's "Get started" guide has been dismissed for good.
///
/// Persisted in SharedPreferences under [_prefsKey]. The X on the card sets
/// it; there is deliberately no way to bring the card back from the UI, so a
/// user who closed the guide is not nagged again on the next launch.
final getStartedHiddenProvider =
    NotifierProvider<GetStartedHiddenNotifier, bool>(
      GetStartedHiddenNotifier.new,
    );

class GetStartedHiddenNotifier extends Notifier<bool> {
  static const String prefsKey = 'get_started_hidden';

  @override
  bool build() => false;

  /// Read the persisted flag. Called once at startup from `AppInitializer`.
  Future<void> loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = prefs.getBool(prefsKey) ?? false;
    } catch (_) {
      // Prefs unavailable (e.g. unit tests) — keep the current value.
    }
  }

  /// Permanently hide the guide.
  Future<void> dismiss() async {
    state = true;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(prefsKey, true);
    } catch (_) {
      // The in-memory dismissal still hides the card for this session.
    }
  }
}
