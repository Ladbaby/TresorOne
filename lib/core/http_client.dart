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

  Future<http.Response> get(
    String path, {
    Map<String, String>? queryParameters,
  }) async {
    final response = await _client
        .get(_uri(path, queryParameters: queryParameters), headers: _headers())
        .timeout(_timeout ?? const Duration(seconds: 10));
    if (response.statusCode == 401) await onAuthError();
    return response;
  }

  Future<http.Response> post(
    String path, {
    Map<String, dynamic>? body,
    Map<String, String>? queryParameters,
  }) async {
    final response = await _client
        .post(
          _uri(path, queryParameters: queryParameters),
          headers: _headers(),
          body: body != null ? jsonEncode(body) : null,
        )
        .timeout(_timeout ?? const Duration(seconds: 10));
    if (response.statusCode == 401) await onAuthError();
    return response;
  }

  Future<http.Response> put(String path, {Map<String, dynamic>? body}) async {
    final response = await _client
        .put(
          _uri(path),
          headers: _headers(),
          body: body != null ? jsonEncode(body) : null,
        )
        .timeout(_timeout ?? const Duration(seconds: 10));
    if (response.statusCode == 401) await onAuthError();
    return response;
  }

  Future<http.Response> delete(String path) async {
    final response = await _client
        .delete(_uri(path), headers: _headers())
        .timeout(_timeout ?? const Duration(seconds: 10));
    if (response.statusCode == 401) await onAuthError();
    return response;
  }
}
