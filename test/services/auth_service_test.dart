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
    test('returns token on success', () async {
      when(
        () => mockClient.post(
          any(),
          headers: any(named: 'headers'),
          body: any(named: 'body'),
        ),
      ).thenAnswer((_) async => http.Response('{"token":"jwt-abc-123"}', 200));

      final token = await service.login('admin');

      expect(token, 'jwt-abc-123');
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

  group('AuthService.refreshToken', () {
    test('returns new token on success', () async {
      when(
        () => mockClient.post(any(), headers: any(named: 'headers')),
      ).thenAnswer((_) async => http.Response('{"token":"jwt-new-456"}', 200));

      final token = await service.refreshToken();
      expect(token, 'jwt-new-456');
    });
  });
}
