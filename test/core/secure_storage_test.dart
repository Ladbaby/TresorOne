import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/core/secure_storage.dart';

void main() {
  group('SecureStorageResult', () {
    test('sealed subtypes are distinguishable', () {
      const a = SecureStorageFound('v');
      const b = SecureStorageNotFound();
      final c = SecureStorageKeystoreError(Exception('x'));

      expect(a, isA<SecureStorageFound>());
      expect(b, isA<SecureStorageNotFound>());
      expect(c, isA<SecureStorageKeystoreError>());
    });
  });

  group('SecureStorage', () {
    late SecureStorage storage;

    setUp(() {
      // FlutterSecureStorage has a method-channel based backing on Android
      // and a non-trivial in-memory one on test host. We don't mock the
      // channel here; the in-process platform registration is enough for
      // these read/write assertions. If running in an environment where
      // MethodChannel.invokeMethod throws (e.g. plain `dart test`), tests
      // will surface those errors via the new diagnostic path.
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
      storage = SecureStorage();
    });

    tearDown(() {
      FlutterSecureStorage.setMockInitialValues(<String, String>{});
    });

    group('readWithResult', () {
      test('returns SecureStorageNotFound for a missing key', () async {
        final result = await storage.readWithResult(
          'definitely_not_present_${DateTime.now().microsecondsSinceEpoch}',
        );
        expect(result, isA<SecureStorageNotFound>());
      });

      test('returns SecureStorageFound for an existing key', () async {
        const key = 'ss_found_test_key';
        await storage.write(key, 'found_value');
        try {
          final result = await storage.readWithResult(key);
          expect(result, isA<SecureStorageFound>());
          expect((result as SecureStorageFound).value, 'found_value');
        } finally {
          await storage.delete(key);
        }
      });
    });

    group('readWithRetry', () {
      test('returns null for a missing key (no retry needed)', () async {
        final value = await storage.readWithRetry(
          'definitely_not_present_${DateTime.now().microsecondsSinceEpoch}',
          maxAttempts: 3,
        );
        expect(value, isNull);
      });

      test('returns the value for an existing key', () async {
        const key = 'ss_retry_test_key';
        await storage.write(key, 'retry_value');
        try {
          final value = await storage.readWithRetry(key);
          expect(value, 'retry_value');
        } finally {
          await storage.delete(key);
        }
      });

      test('honors a custom delay without throwing', () async {
        // Smoke test: confirms the call shape is accepted and returns
        // (even if the channel is unavailable in plain `dart test`).
        final value = await storage.readWithRetry(
          'definitely_not_present_x',
          maxAttempts: 2,
          delay: const Duration(milliseconds: 10),
        );
        expect(value, isNull);
      });
    });

    group('read (backward compatibility)', () {
      test('returns null for a missing key', () async {
        final value = await storage.read(
          'definitely_not_present_${DateTime.now().microsecondsSinceEpoch}',
        );
        expect(value, isNull);
      });

      test('returns the value for an existing key', () async {
        const key = 'ss_legacy_test_key';
        await storage.write(key, 'legacy_value');
        try {
          final value = await storage.read(key);
          expect(value, 'legacy_value');
        } finally {
          await storage.delete(key);
        }
      });
    });
  });
}
