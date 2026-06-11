import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/http_client.dart';

/// Handles authentication with the Tresor admin API.
class AuthService {
  final ApiClient _client;

  AuthService(this._client);

  /// Login with admin password, returns JWT token.
  Future<String> login(String password) async {
    final response = await _client.post(
      '${Constants.apiAuth}/login',
      body: {'password': password},
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return json['token'] as String;
    }
    throw _parseError(response);
  }

  /// Check whether auth is enabled on the server.
  Future<bool> checkAuthStatus() async {
    final response = await _client.get('${Constants.apiAuth}/status');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return json['auth_enabled'] as bool;
    }
    throw _parseError(response);
  }

  /// Refresh an expired JWT token.
  Future<String> refreshToken() async {
    final response = await _client.post('${Constants.apiAuth}/refresh');
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return json['token'] as String;
    }
    throw _parseError(response);
  }

  Exception _parseError(http.Response response) {
    String message = 'HTTP ${response.statusCode}';
    if (response.body.isNotEmpty) {
      try {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        message = json['error'] ?? response.reasonPhrase ?? message;
      } catch (_) {
        message = response.reasonPhrase ?? message;
      }
    }
    return Exception('Auth error: $message');
  }
}
