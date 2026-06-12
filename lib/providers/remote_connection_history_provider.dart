import 'dart:convert';

import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/remote_config.dart';

part 'remote_connection_history_provider.g.dart';

/// Manages the list of known remote connections stored locally.
///
/// Remotes are persisted via SharedPreferences and available even when
/// disconnected. The list is ordered by most recent connection first.
@Riverpod(keepAlive: true)
class RemoteConnectionHistory extends _$RemoteConnectionHistory {
  static const String _prefsKey = 'known_remotes';
  static const int _maxRemotes = 10;

  @override
  AsyncValue<List<RemoteConfig>> build() {
    return const AsyncValue.data([]);
  }

  /// Load persisted remotes from SharedPreferences.
  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = prefs.getStringList(_prefsKey) ?? [];
      final remotes = jsonList
          .map(
            (jsonStr) => RemoteConfig.fromJson(
              jsonDecode(jsonStr) as Map<String, dynamic>,
            ),
          )
          .toList();
      state = AsyncValue.data(remotes);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Persist current remotes list to SharedPreferences.
  Future<void> _persist(List<RemoteConfig> remotes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefsKey,
      remotes.map((r) => jsonEncode(r.toJson())).toList(),
    );
  }

  /// Add or update a remote connection entry.
  ///
  /// If a remote with the same endpoint already exists, it's updated
  /// (password may change, timestamp refreshed) and moved to the front.
  /// New remotes are prepended. Excess entries beyond [_maxRemotes] are dropped.
  Future<void> addOrUpdate(RemoteConfig remote) async {
    final current = state.value ?? [];
    final existingIndex = current.indexWhere(
      (r) => r.endpoint == remote.endpoint,
    );

    List<RemoteConfig> updated;
    if (existingIndex >= 0) {
      // Update existing: merge new values, refresh timestamp
      final existing = current[existingIndex];
      updated = List<RemoteConfig>.from(current)..removeAt(existingIndex);
      updated.insert(
        0,
        existing.copyWith(
          adminPassword: remote.adminPassword ?? existing.adminPassword,
          lastConnectedAt: DateTime.now(),
        ),
      );
    } else {
      // Brand new remote
      updated = List<RemoteConfig>.from(current);
      updated.insert(0, remote.copyWith(lastConnectedAt: DateTime.now()));
    }

    // Trim to max
    while (updated.length > _maxRemotes) {
      updated.removeLast();
    }

    state = AsyncValue.data(updated);
    await _persist(updated);
  }

  /// Remove a remote by endpoint.
  Future<void> remove(String endpoint) async {
    final current = state.value ?? [];
    if (!current.any((r) => r.endpoint == endpoint)) return;

    final updated = current.where((r) => r.endpoint != endpoint).toList();
    state = AsyncValue.data(updated);
    await _persist(updated);
  }

  /// Check if a remote with the given endpoint is already stored.
  bool contains(String endpoint) {
    final current = state.value ?? [];
    return current.any((r) => r.endpoint == endpoint);
  }

  /// Look up a stored remote by endpoint.
  RemoteConfig? findByEndpoint(String endpoint) {
    final current = state.value ?? [];
    try {
      return current.firstWhere((r) => r.endpoint == endpoint);
    } on StateError {
      return null;
    }
  }
}
