import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/services/auth_service.dart';
import 'package:tresor_one/core/http_client.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockHttpClient mockClient;
  late ApiClient apiClient;
  late AuthService service;

  setUp(() {
    registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
    registerFallbackValue(<String, String>{});
    registerFallbackValue(<String, dynamic>{});
    mockClient = MockHttpClient();
    apiClient = ApiClient(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:11510',
    );
    service = AuthService(apiClient);
  });

  group('AuthService.login', () {
    test('returns password as token on success (cookie-based auth)', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response('{"ok":true}', 200));

      final token = await service.login('admin');

      // Tresor v0.4.4+ returns {"ok":true} + sets cookie. The password
      // itself is returned to be used as Bearer token (backwards compat).
      expect(token, 'admin');
      verify(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: '{"password":"admin"}',
        ),
      ).called(1);
    });

    test('throws on failure', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer(
        (_) async => http.Response('{"error":"Invalid password"}', 401),
      );

      expect(() => service.login('wrong'), throwsException);
    });
  });

  group('AuthService.checkAuthStatus', () {
    test('returns true when auth enabled', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('{"auth_enabled":true}', 200));

      final result = await service.checkAuthStatus();
      expect(result, true);
    });

    test('returns false when auth disabled', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('{"auth_enabled":false}', 200));

      final result = await service.checkAuthStatus();
      expect(result, false);
    });
  });

  group('AuthService.checkAuthStatusWithResult', () {
    test('returns AuthStatusOk(authEnabled: true) on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('{"auth_enabled":true}', 200));

      final result = await service.checkAuthStatusWithResult();

      expect(result, isA<AuthStatusOk>());
      expect((result as AuthStatusOk).authEnabled, isTrue);
    });

    test('returns AuthStatusOk(authEnabled: false) on 200', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('{"auth_enabled":false}', 200));

      final result = await service.checkAuthStatusWithResult();

      expect(result, isA<AuthStatusOk>());
      expect((result as AuthStatusOk).authEnabled, isFalse);
    });

    test('returns AuthStatusUnauthorized on HTTP 401', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response('{"error":"invalid token"}', 401),
      );

      final result = await service.checkAuthStatusWithResult();

      expect(result, isA<AuthStatusUnauthorized>());
    });

    test('returns AuthStatusError on network/transport failure', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenThrow(Exception('connection refused'));

      final result = await service.checkAuthStatusWithResult();

      expect(result, isA<AuthStatusError>());
      expect((result as AuthStatusError).error, isA<Exception>());
    });
  });
}
