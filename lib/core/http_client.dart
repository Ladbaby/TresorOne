import 'dart:convert';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:http/http.dart' as http;

/// HTTP client wrapper with auth headers, base URL, request timeout,
/// and optional cookie persistence.
///
/// Tresor v0.4.4+ uses cookie-based session auth (with the password as a
/// Bearer token as a backwards-compat fallback). When a [cookieJar] is
/// supplied, `Set-Cookie` headers from responses are saved into the jar and
/// replayed on subsequent requests to the same origin — required for
/// authenticated endpoints that don't accept Bearer tokens.
class ApiClient {
  final http.Client _client;
  String _baseUrl;
  String? _token;
  Duration? _timeout;
  final CookieJar? _cookieJar;

  /// Callback invoked on 401 — assign to handle token refresh
  Future<void> Function() onAuthError = () async {};

  ApiClient({
    required http.Client client,
    required String baseUrl,
    String? token,
    Duration? timeout,
    CookieJar? cookieJar,
  }) : _client = client,
       _baseUrl = baseUrl,
       _token = token,
       _timeout = timeout,
       _cookieJar = cookieJar;

  String get baseUrl => _baseUrl;
  String? get token => _token;

  /// Update the base URL (e.g., when switching servers)
  void setBaseUrl(String url) => _baseUrl = url;

  /// Update the auth token
  void setToken(String? newToken) => _token = newToken;

  /// Set request timeout
  void setTimeout(Duration timeout) => _timeout = timeout;

  /// Clear all cookies in the jar (call on disconnect so the next connect
  /// starts with a clean session and a stale cookie from a previous endpoint
  /// can't be sent to a different one).
  Future<void> clearCookies() async {
    await _cookieJar?.deleteAll();
  }

  /// Parse an HTTP error response into a descriptive exception.
  /// Extracts the server's error message from JSON when available,
  /// falling back to the HTTP reason phrase or status code.
  static Exception parseError(http.Response response, {String prefix = 'API'}) {
    String message = 'HTTP ${response.statusCode}';
    if (response.body.isNotEmpty) {
      try {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        message = json['error'] ?? response.reasonPhrase ?? message;
      } catch (_) {
        message = response.reasonPhrase ?? message;
      }
    }
    return Exception('$prefix error: $message');
  }

  void dispose() => _client.close();

  /// Build a full URI from a relative path
  Uri _uri(String path, {Map<String, String>? queryParameters}) =>
      Uri.parse('$_baseUrl$path').replace(queryParameters: queryParameters);

  /// Build headers with optional auth and cookies.
  Future<Map<String, String>> _headers(
    Uri uri, {
    Map<String, String>? extra,
  }) async {
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
      'Accept': 'application/json',
      if (_token != null) 'Authorization': 'Bearer $_token',
      if (extra != null) ...extra,
    };
    if (_cookieJar != null) {
      final cookies = await _cookieJar.loadForRequest(uri);
      if (cookies.isNotEmpty) {
        headers['Cookie'] = cookies
            .map((c) => '${c.name}=${c.value}')
            .join('; ');
      }
    }
    return headers;
  }

  /// Persist cookies from a response, if any.
  void _saveResponseCookies(Uri uri, http.Response response) {
    if (_cookieJar == null) return;
    final setCookies = response.headers['set-cookie'];
    if (setCookies == null || setCookies.isEmpty) return;

    // The Dart `http` package joins multiple Set-Cookie header values with
    // ",". So a single response with two Set-Cookie headers arrives as one
    // comma-joined string like:
    //   "tresor_token=abc; Path=/api/; Max-Age=31536000,
    //    tresor_token=; Path=/; Max-Age=0"
    //
    // Cookie attribute values can also contain commas (e.g. Expires=Thu, 01
    // Jan 2025), so splitting blindly on "," corrupts single cookies.
    //
    // Strategy: try to parse the whole string as a single Set-Cookie first.
    // If that succeeds, there is exactly one cookie. If it fails, split the
    // string on "," and try to parse each segment; any segment that fails to
    // parse is treated as a continuation of the previous cookie's attributes
    // and is appended to it before re-trying to parse.
    final cookies = <Cookie>[];
    final firstSuccess = _tryParse(setCookies);
    if (firstSuccess != null) {
      cookies.add(firstSuccess);
    } else {
      // Split on "," and reassemble fragments that fail to parse individually
      // (likely a continuation of a previous cookie's attributes).
      final segments = setCookies.split(',');
      var pending = '';
      for (final seg in segments) {
        final candidate = pending.isEmpty
            ? seg.trim()
            : '$pending,${seg.trim()}';
        final parsed = _tryParse(candidate);
        if (parsed != null) {
          cookies.add(parsed);
          pending = '';
        } else {
          pending = candidate;
        }
      }
    }

    if (cookies.isNotEmpty) {
      _cookieJar.saveFromResponse(uri, cookies).catchError((_) {});
    }
  }

  /// Attempt to parse a single Set-Cookie header value into a [Cookie].
  /// Returns null if parsing fails.
  Cookie? _tryParse(String value) {
    try {
      return Cookie.fromSetCookieValue(value);
    } catch (_) {
      return null;
    }
  }

  /// Execute an HTTP request with 401 handling.
  ///
  /// When a 401 response is received, [onAuthError] fires to handle the
  /// auth failure. No retry is performed — Tresor v0.4.4+ uses cookie-based
  /// session auth with no token refresh. A 401 means the session is
  /// permanently invalid.
  Future<http.Response> _execute(
    Future<http.Response> Function() request,
    Uri uri, {
    required bool allowRetry,
    Duration? timeout,
  }) async {
    var response = await request().timeout(
      timeout ?? _timeout ?? const Duration(seconds: 10),
    );
    _saveResponseCookies(uri, response);
    if (response.statusCode == 401 && allowRetry) {
      await onAuthError();
    }
    return response;
  }

  Future<http.Response> get(
    String path, {
    Map<String, String>? queryParameters,
  }) async {
    final uri = _uri(path, queryParameters: queryParameters);
    final headers = await _headers(uri);
    return _execute(
      () => _client.get(uri, headers: headers),
      uri,
      allowRetry: true,
    );
  }

  /// [timeout] overrides the response wait for this request only. It does not
  /// cancel the underlying HTTP request or alter the client's default timeout.
  Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    String? rawJsonBody,
    Map<String, String>? queryParameters,
    Duration? timeout,
  }) async {
    if (body != null && rawJsonBody != null) {
      throw ArgumentError('body and rawJsonBody are mutually exclusive');
    }
    final uri = _uri(path, queryParameters: queryParameters);
    final headers = await _headers(uri);
    return _execute(
      () => _client.post(
        uri,
        headers: headers,
        body: rawJsonBody ?? (body != null ? jsonEncode(body) : null),
      ),
      uri,
      allowRetry: true,
      timeout: timeout,
    );
  }

  Future<http.Response> put(String path, {Map<String, dynamic>? body}) async {
    final uri = _uri(path);
    final headers = await _headers(uri);
    return _execute(
      () => _client.put(
        uri,
        headers: headers,
        body: body != null ? jsonEncode(body) : null,
      ),
      uri,
      allowRetry: true,
    );
  }

  Future<http.Response> delete(String path) async {
    final uri = _uri(path);
    final headers = await _headers(uri);
    return _execute(
      () => _client.delete(uri, headers: headers),
      uri,
      allowRetry: true,
    );
  }
}
