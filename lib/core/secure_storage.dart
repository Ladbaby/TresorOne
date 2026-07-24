import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Result of a secure-storage read operation.
///
/// Distinguishes between three semantically different outcomes so callers can
/// retry on transient errors (Android Keystore unavailable after device reboot,
/// before first unlock) while treating a missing key as a normal "not found"
/// condition.
sealed class SecureStorageResult {
  const SecureStorageResult();
}

/// The key was found and its value read successfully.
final class SecureStorageFound extends SecureStorageResult {
  const SecureStorageFound(this.value);
  final String value;
}

/// The key does not exist in secure storage.
final class SecureStorageNotFound extends SecureStorageResult {
  const SecureStorageNotFound();
}

/// Secure-storage read failed due to an infrastructure error (e.g. Android
/// Keystore unavailable after reboot). This can be transient; callers may
/// wish to retry.
final class SecureStorageKeystoreError extends SecureStorageResult {
  const SecureStorageKeystoreError(this.error);
  final Object error;
}

/// Platform-native secure storage for sensitive data.
/// Uses OS-level encryption: Windows DPAPI, macOS Keychain, Linux libsecret,
/// Android EncryptedSharedPreferences (Keystore-backed).
class SecureStorage {
  SecureStorage._() {
    _instance = const FlutterSecureStorage();
  }

  static SecureStorage? _instanceRef;
  late FlutterSecureStorage _instance;

  factory SecureStorage() {
    _instanceRef ??= SecureStorage._();
    return _instanceRef!;
  }

  /// Read a value from secure storage.
  ///
  /// Returns `null` if the key is not present **or** if a transient Keystore
  /// error occurs (e.g. Android Keystore unavailable after reboot). Use
  /// [readWithResult] if you need to distinguish these two cases, or
  /// [readWithRetry] for automatic retry on transient errors.
  Future<String?> read(String key) async {
    final result = await readWithResult(key);
    return switch (result) {
      SecureStorageFound(:final value) => value,
      SecureStorageNotFound() => null,
      SecureStorageKeystoreError() => null,
    };
  }

  /// Read a value from secure storage with a structured result.
  ///
  /// Unlike [read], this distinguishes between:
  /// - **found**: key exists, value returned
  /// - **notFound**: key does not exist in storage
  /// - **keystoreError**: infrastructure error (Android Keystore unavailable
  ///   after reboot, etc.). May be transient; consider retrying.
  Future<SecureStorageResult> readWithResult(String key) async {
    try {
      final value = await _instance.read(key: key);
      if (value != null) {
        return SecureStorageFound(value);
      }
      return const SecureStorageNotFound();
    } on Object catch (e) {
      // On Android, flutter_secure_storage throws PlatformException when
      // Keystore is unavailable. Surface this for diagnostics in debug builds.
      assert(() {
        debugPrint('[SecureStorage] Keystore error reading "$key": $e');
        return true;
      }());
      return SecureStorageKeystoreError(e);
    }
  }

  /// Read a value with automatic retry on [SecureStorageKeystoreError].
  ///
  /// On Android, the Keystore can be temporarily unavailable (e.g. after
  /// device reboot until first unlock). This method retries up to [maxAttempts]
  /// times, sleeping [delay] between each attempt, and returns the value once
  /// available or `null` if all attempts fail.
  ///
  /// Returns the string value on success, or `null` if the key does not exist
  /// or all retry attempts are exhausted.
  Future<String?> readWithRetry(
    String key, {
    int maxAttempts = 3,
    Duration delay = const Duration(milliseconds: 500),
  }) async {
    assert(maxAttempts > 0, 'maxAttempts must be > 0');
    for (var attempt = 1; attempt <= maxAttempts; attempt++) {
      final result = await readWithResult(key);
      switch (result) {
        case SecureStorageFound(:final value):
          return value;
        case SecureStorageNotFound():
          return null;
        case SecureStorageKeystoreError():
          if (attempt < maxAttempts) {
            await Future<void>.delayed(delay);
          }
      }
    }
    return null;
  }

  /// Write a value to secure storage.
  /// Silently ignores write failures (e.g. unavailable keychain).
  Future<void> write(String key, String value) async {
    try {
      await _instance.write(key: key, value: value);
    } catch (_) {}
  }

  /// Delete a value from secure storage.
  /// Silently ignores delete failures (e.g. file locked by another process).
  Future<void> delete(String key) async {
    try {
      await _instance.delete(key: key);
    } catch (_) {}
  }

  /// Check if a key exists in secure storage.
  Future<bool> containsKey(String key) async {
    final value = await read(key);
    return value != null;
  }
}
