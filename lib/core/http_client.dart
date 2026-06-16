import 'dart:convert';

import 'package:http/http.dart' as http;

/// HTTP client wrapper with auth headers, base URL, and request timeout.
class ApiClient {
  final http.Client _client;
  String _baseUrl;
  String? _token;
  Duration? _timeout;

  /// Callback invoked on 401 — assign to handle token refresh
  Future<void> Function() onAuthError = () async {};

  ApiClient({
    required http.Client client,
    required String baseUrl,
    String? token,
    Duration? timeout,
  }) : _client = client,
       _baseUrl = baseUrl,
       _token = token,
       _timeout = timeout;

  String get baseUrl => _baseUrl;
  String? get token => _token;

  /// Update the base URL (e.g., when switching servers)
  void setBaseUrl(String url) => _baseUrl = url;

  /// Update the auth token
  void setToken(String? newToken) => _token = newToken;

  /// Set request timeout
  void setTimeout(Duration timeout) => _timeout = timeout;

  /// Close the underlying HTTP client to free resources.
  void dispose() => _client.close();

  /// Build a full URI from a relative path
  Uri _uri(String path, {Map<String, String>? queryParameters}) =>
      Uri.parse('$_baseUrl$path').replace(queryParameters: queryParameters);

  /// Build headers with optional auth
  Map<String, String> _headers({Map<String, String>? extra}) {
    final headers = <String, String>{
      'Content-Type': 'application/json; charset=UTF-8',
      'Accept': 'application/json',
      if (_token != null) 'Authorization': 'Bearer $_token',
      if (extra != null) ...extra,
    };
    return headers;
  }

  /// Execute an HTTP request with automatic 401 retry.
  ///
  /// When a 401 response is received, [onAuthError] fires to refresh the auth
  /// token. If the token was successfully updated, the request is retried once
  /// with the new token. This prevents every API call from failing after a JWT
  /// expiry even after a successful refresh.
  Future<http.Response> _execute(
    Future<http.Response> Function() request, {
    required bool allowRetry,
  }) async {
    final oldToken = _token;
    var response = await request().timeout(
      _timeout ?? const Duration(seconds: 10),
    );
    if (response.statusCode == 401 && allowRetry) {
      await onAuthError();
      // Retry only if the token actually changed (refresh succeeded).
      if (_token != null && _token != oldToken) {
        response = await request().timeout(
          _timeout ?? const Duration(seconds: 10),
        );
      }
    }
    return response;
  }

  Future<http.Response> get(
    String path, {
    Map<String, String>? queryParameters,
  }) =>
      _execute(
        () => _client.get(
          _uri(path, queryParameters: queryParameters),
          headers: _headers(),
        ),
        allowRetry: true,
      );

  Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
  }) =>
      _execute(
        () => _client.post(
          _uri(path, queryParameters: queryParameters),
          headers: _headers(),
          body: body != null ? jsonEncode(body) : null,
        ),
        allowRetry: true,
      );

  Future<http.Response> put(
    String path, {
    Map<String, dynamic>? body,
  }) =>
      _execute(
        () => _client.put(
          _uri(path),
          headers: _headers(),
          body: body != null ? jsonEncode(body) : null,
        ),
        allowRetry: true,
      );

  Future<http.Response> delete(String path) =>
      _execute(() => _client.delete(_uri(path), headers: _headers()),
          allowRetry: true);
}
