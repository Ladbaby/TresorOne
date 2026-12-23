import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/connection_config.dart';

/// Dismissed server identities, keyed by [ConnectionConfig.serverIdentity].
///
/// The guide's X applies to the server the user was looking at, so dismissing
/// it on one daemon must not silence the checklist on another. Persisted in
/// SharedPreferences as a string list under [prefsKey].
final getStartedHiddenServersProvider =
    NotifierProvider<GetStartedHiddenServersNotifier, Set<String>>(
      GetStartedHiddenServersNotifier.new,
    );

class GetStartedHiddenServersNotifier extends Notifier<Set<String>> {
  static const String prefsKey = 'get_started_hidden_servers';

  /// Single-flag key used before dismissal became per-server. Read only to
  /// migrate an existing install's dismissal onto the server that saved it;
  /// never written.
  static const String legacyPrefsKey = 'get_started_hidden';

  @override
  Set<String> build() => const {};

  /// Read the persisted dismissals. Called once at startup from `AppInitializer`.
  Future<void> loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getStringList(prefsKey);
      state = raw == null ? const {} : raw.toSet();
    } catch (_) {
      // Prefs unavailable (e.g. unit tests) — keep the current value.
    }
  }

  /// Adopt a pre-per-server dismissal for [serverIdentity], once.
  Future<void> adoptLegacyDismissal(String serverIdentity) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (prefs.getBool(legacyPrefsKey) != true) return;
      if (state.contains(serverIdentity)) return;
      final next = {...state, serverIdentity};
      state = next;
      await prefs.setStringList(prefsKey, next.toList());
      await prefs.remove(legacyPrefsKey);
    } catch (_) {
      // Migration is best-effort: the legacy flag stays for the next launch.
    }
  }

  /// Hide the guide for [serverIdentity] only.
  Future<void> dismiss(String serverIdentity) async {
    final next = {...state, serverIdentity};
    state = next;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(prefsKey, next.toList());
    } catch (_) {
      // The in-memory dismissal still hides the card for this session.
    }
  }
}
