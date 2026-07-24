import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';

/// Result of an auth-status check.
///
/// Distinguishes between auth-enabled, auth-disabled, explicit auth rejection
/// (HTTP 401), and transient errors (network timeout, daemon unreachable) so
/// callers can decide whether to retain or discard a stored password.
sealed class AuthStatusResult {
  const AuthStatusResult();
}

/// Auth status retrieved successfully.
final class AuthStatusOk extends AuthStatusResult {
  const AuthStatusOk(this.authEnabled);
  final bool authEnabled;
}

/// Server returned 401 Unauthorized — the persisted password has been
/// rejected by the server. Callers should delete the password.
final class AuthStatusUnauthorized extends AuthStatusResult {
  const AuthStatusUnauthorized();
}

/// Server unreachable or returned an unexpected error. This is a transient
/// failure — the password should be retained.
final class AuthStatusError extends AuthStatusResult {
  const AuthStatusError(this.error);
  final Object error;
}

/// Handles authentication with the Tresor admin API.
class AuthService {
  final ApiClient _client;

  AuthService(this._client);

  /// Login with admin password.
  ///
  /// Tresor v0.4.4+ returns `{"ok": true}` and sets a session cookie. The
  /// admin password is returned for use as a Bearer token on subsequent
  /// requests — the Tresor auth middleware accepts the raw password as a
  /// Bearer token (backwards-compat mode).
  Future<String> login(String password) async {
    final response = await _client.post(
      '${Constants.apiAuth}/login',
      body: {'password': password},
    );

    if (response.statusCode >= 200 && response.statusCode < 300) {
      return password; // use password itself as Bearer token
    }
    throw ApiClient.parseError(response, prefix: 'Auth');
  }

  /// Check whether auth is enabled on the server.
  ///
  /// Returns `true` if auth is enabled, `false` if auth is disabled.
  /// Throws on any error (server unreachable, 401, etc.).
  /// For callers that need to distinguish 401 from transient errors, use
  /// [checkAuthStatusWithResult] instead.
  Future<bool> checkAuthStatus() async {
    final result = await checkAuthStatusWithResult();
    return switch (result) {
      AuthStatusOk(:final authEnabled) => authEnabled,
      AuthStatusUnauthorized() => throw Exception(
        'Auth error: server rejected credentials (401)',
      ),
      AuthStatusError(:final error) => throw error,
    };
  }

  /// Check auth status with structured result.
  ///
  /// Distinguishes between:
  /// - **Ok**: server reachable; [AuthStatusOk.authEnabled] tells whether
  ///   auth is required
  /// - **Unauthorized**: server returned 401 — the persisted password has
  ///   been rejected and should be discarded
  /// - **Error**: transient error (network timeout, daemon unreachable) —
  ///   the persisted password is still valid and should be retained
  Future<AuthStatusResult> checkAuthStatusWithResult() async {
    try {
      final response = await _client.get('${Constants.apiAuth}/status');
      if (response.statusCode == 200) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return AuthStatusOk(json['auth_enabled'] as bool);
      }
      if (response.statusCode == 401) {
        return const AuthStatusUnauthorized();
      }
      throw ApiClient.parseError(response, prefix: 'Auth');
    } on Object catch (e) {
      return AuthStatusError(e);
    }
  }
}
