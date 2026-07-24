import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/secure_storage.dart';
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

  final _secureStorage = SecureStorage();

  @override
  AsyncValue<List<RemoteConfig>> build() {
    return const AsyncValue.data([]);
  }

  /// Load persisted remotes from SharedPreferences.
  /// Passwords are read from secure storage with retry on transient Keystore
  /// errors (Android: may be unavailable shortly after device reboot).
  ///
  /// If secure storage is unavailable for a remote, the remote is still
  /// included in the list but with [RemoteConfig.adminPassword] set to null.
  /// The UI will prompt the user to re-enter the password when they tap it.
  Future<void> load() async {
    state = const AsyncValue.loading();
    try {
      final prefs = await SharedPreferences.getInstance();
      final jsonList = prefs.getStringList(_prefsKey) ?? [];
      final remotes = <RemoteConfig>[];
      var missingPasswordCount = 0;
      for (final jsonStr in jsonList) {
        final json = jsonDecode(jsonStr) as Map<String, dynamic>;
        var remote = RemoteConfig.fromJson(json);
        // Legacy migration: if old JSON had admin_password, move to secure storage
        final legacyPassword = json['admin_password'] as String?;
        if (legacyPassword != null) {
          await _secureStorage.write(remote.endpoint, legacyPassword);
          remote = remote.copyWith(adminPassword: legacyPassword);
        } else {
          // Read with retry. On Android the Keystore can be temporarily
          // unavailable (e.g. just after device reboot, before first
          // unlock); a few short retries usually recover the password.
          final password = await _secureStorage.readWithRetry(
            remote.endpoint,
            maxAttempts: 3,
            delay: const Duration(milliseconds: 500),
          );
          if (password != null) {
            remote = remote.copyWith(adminPassword: password);
          } else {
            missingPasswordCount++;
          }
        }
        remotes.add(remote);
      }
      assert(() {
        if (missingPasswordCount > 0) {
          debugPrint(
            '[RemoteConnectionHistory] Secure-storage password unavailable '
            'for $missingPasswordCount remote(s); user will be prompted to '
            're-enter the password on next connect attempt.',
          );
        }
        return true;
      }());
      state = AsyncValue.data(remotes);
    } catch (e, st) {
      state = AsyncValue.error(e, st);
    }
  }

  /// Persist current remotes list to SharedPreferences (without passwords).
  /// Passwords are stored separately via secure storage.
  Future<void> _persist(List<RemoteConfig> remotes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setStringList(
      _prefsKey,
      remotes.map((r) => jsonEncode(r.toJsonForStorage())).toList(),
    );
    // Write passwords to secure storage
    for (final remote in remotes) {
      if (remote.adminPassword != null) {
        await _secureStorage.write(remote.endpoint, remote.adminPassword!);
      }
    }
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
    // Delete password from secure storage
    await _secureStorage.delete(endpoint);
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
