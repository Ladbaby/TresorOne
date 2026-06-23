import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Platform-native secure storage for sensitive data.
/// Uses OS-level encryption: Windows DPAPI, macOS Keychain, Linux libsecret.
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
  /// Returns null on any error (corrupt DPAPI data, locked file, etc.).
  Future<String?> read(String key) async {
    try {
      return await _instance.read(key: key);
    } catch (_) {
      return null;
    }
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
