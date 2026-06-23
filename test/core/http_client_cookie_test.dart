import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:mocktail/mocktail.dart';
import 'package:tresor_one/core/http_client.dart';

class MockHttpClient extends Mock implements http.Client {}

void main() {
  late MockHttpClient mockClient;
  late ApiClient apiClient;
  late CookieJar jar;

  setUp(() {
    registerFallbackValue(Uri.parse('http://127.0.0.1:11510/test'));
    mockClient = MockHttpClient();
    jar = CookieJar();
    apiClient = ApiClient(
      client: mockClient,
      baseUrl: 'http://127.0.0.1:11510',
      cookieJar: jar,
    );
  });

  group('cookie persistence', () {
    test(
      'parses two Set-Cookie headers joined by "," (Tresor login format)',
      () async {
        // Tresor v0.4.4+ sets two Set-Cookie headers on /api/auth/login:
        //   1. tresor_token=<session>; Path=/api/; ...; Max-Age=31536000
        //   2. tresor_token=; Path=/; ...; Max-Age=0  (clears legacy cookie)
        // The Dart `http` package joins them with ",".
        when(
          () => mockClient.get(any(), headers: any(named: 'headers')),
        ).thenAnswer(
          (_) async => http.Response(
            '[]',
            200,
            headers: {
              'content-type': 'application/json',
              'set-cookie':
                  'tresor_token=abc123def456; Path=/api/; HttpOnly; SameSite=Lax; Max-Age=31536000,tresor_token=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0',
            },
          ),
        );

        await apiClient.get('/api/downstreams');

        // Allow the fire-and-forget saveFromResponse to complete.
        await Future.delayed(const Duration(milliseconds: 50));

        final uri = Uri.parse('http://127.0.0.1:11510/api/downstreams');
        final cookies = await jar.loadForRequest(uri);
        expect(
          cookies,
          hasLength(1),
          reason: 'Should have exactly one valid session cookie',
        );
        expect(cookies.first.name, 'tresor_token');
        expect(cookies.first.value, 'abc123def456');
      },
    );

    test('saves single Set-Cookie header unchanged', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[]',
          200,
          headers: {
            'content-type': 'application/json',
            'set-cookie': 'session=xyz; Path=/; HttpOnly',
          },
        ),
      );

      await apiClient.get('/api/test');
      await Future.delayed(const Duration(milliseconds: 50));

      final uri = Uri.parse('http://127.0.0.1:11510/api/test');
      final cookies = await jar.loadForRequest(uri);
      expect(cookies, hasLength(1));
      expect(cookies.first.name, 'session');
      expect(cookies.first.value, 'xyz');
    });

    test('sends Cookie header on subsequent requests', () async {
      final receivedHeaders = <String, String>{};
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer((invocation) async {
        receivedHeaders.addAll(
          invocation.namedArguments[#headers] as Map<String, String>,
        );
        // First response: login sets the cookie
        // Second response: data
        return http.Response(
          '[]',
          200,
          headers: {
            'content-type': 'application/json',
            if (receivedHeaders['Cookie'] == null)
              'set-cookie':
                  'tresor_token=sessionToken; Path=/api/; HttpOnly; SameSite=Lax; Max-Age=31536000,tresor_token=; Path=/; HttpOnly; SameSite=Lax; Max-Age=0',
          },
        );
      });

      // First call: triggers login (no cookie yet)
      await apiClient.get('/api/auth/login');
      await Future.delayed(const Duration(milliseconds: 50));
      // Second call: should send the cookie
      await apiClient.get('/api/downstreams');

      expect(receivedHeaders['Cookie'], isNotNull);
      expect(receivedHeaders['Cookie'], contains('tresor_token=sessionToken'));
    });

    test('clearCookies removes all stored cookies', () async {
      when(
        () => mockClient.get(any(), headers: any(named: 'headers')),
      ).thenAnswer(
        (_) async => http.Response(
          '[]',
          200,
          headers: {'set-cookie': 'session=abc; Path=/; HttpOnly'},
        ),
      );

      await apiClient.get('/api/login');
      await Future.delayed(const Duration(milliseconds: 50));

      final uri = Uri.parse('http://127.0.0.1:11510/api/downstreams');
      expect(await jar.loadForRequest(uri), isNotEmpty);

      await apiClient.clearCookies();

      expect(await jar.loadForRequest(uri), isEmpty);
    });
  });
}
