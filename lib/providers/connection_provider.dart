import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/connection_config.dart';
import 'api_client_provider.dart';
import 'log_provider.dart';
import 'downstream_provider.dart';
import 'alias_provider.dart';
import 'rule_provider.dart';
import 'plugin_provider.dart';
import 'config_provider.dart';

part 'connection_provider.g.dart';

/// State of the current connection to a Tresor daemon.
class ConnectionState {
  final ConnectionConfig config;
  final String? token;
  final bool isConnected;

  const ConnectionState({
    required this.config,
    this.token,
    this.isConnected = false,
  });

  /// Factory for a disconnected state.
  factory ConnectionState.disconnected({required ConnectionConfig config}) {
    return ConnectionState(config: config, token: null, isConnected: false);
  }

  /// Factory for a connected state.
  factory ConnectionState.connected({
    required ConnectionConfig config,
    required String token,
  }) {
    return ConnectionState(config: config, token: token, isConnected: true);
  }

  ConnectionState copyWith({
    ConnectionConfig? config,
    String? token,
    bool? isConnected,
  }) {
    return ConnectionState(
      config: config ?? this.config,
      token: token ?? this.token,
      isConnected: isConnected ?? this.isConnected,
    );
  }
}

@Riverpod(keepAlive: true)
class ConnectionNotifier extends _$ConnectionNotifier {
  static const String _configKey = 'connection_config';
  static const String _tokenKey = 'auth_token';

  Timer? _jwtRefreshTimer;
  Timer? _healthCheckTimer;
  Completer<void>? _refreshLock;
  bool _isReconnecting = false;

  @override
  ConnectionState build() {
    return ConnectionState.disconnected(
      config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
    );
  }

  /// Helper: update the cached API client token, silently skipping if unavailable.
  void _updateApiClientToken(String token) {
    try {
      ref.read(apiClientProvider).setToken(token);
    } catch (_) {
      // apiClientProvider not available in test context
    }
  }

  /// Refresh all data providers after a connection is established.
  ///
  /// Data providers are [Riverpod(keepAlive: true)] with [build] returning
  /// [AsyncValue.loading]. Their [refresh] methods check [isConnected]
  /// before fetching. Calling refresh here ensures data starts loading
  /// immediately after login, even if no screen is actively watching the
  /// provider yet.
  ///
  /// Deferred via [Future.microtask] to avoid "modifying a provider while
  /// the widget tree was building" errors when called from [loadPersisted]
  /// (runs inside postFrameCallback).
  void _refreshDataProviders() {
    Future.microtask(() {
      try {
        ref.read(downstreamsProvider.notifier).refresh();
      } catch (_) {}
      try {
        ref.read(aliasesProvider.notifier).refresh();
      } catch (_) {}
      try {
        ref.read(rulesProvider.notifier).refresh();
      } catch (_) {}
      try {
        ref.read(pluginsProvider.notifier).refresh();
      } catch (_) {}
      try {
        ref.read(runtimeConfigNotifierProvider.notifier).refresh();
      } catch (_) {}
    });
  }

  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final configJson = prefs.getString(_configKey);
    final token = prefs.getString(_tokenKey);

    if (configJson != null) {
      final json = jsonDecode(configJson) as Map<String, dynamic>;
      final config = ConnectionConfig.fromJson(json);

      // For local mode, skip verification - the local daemon lifecycle
      // is managed by LocalModeNotifier, which handles health checks.
      if (config.isLocalMode) {
        state = ConnectionState(
          config: config,
          token: token,
          isConnected: token != null,
        );
        if (token != null) {
          _startHealthCheck();
          _updateApiClientToken(token);
          _refreshDataProviders();
        }
        return;
      }

      // Remote mode: verify the connection is still alive before
      // starting background timers. This avoids running health checks
      // and JWT refresh timers for a stale/offline connection.

      // If the persisted token is missing (e.g., cleared by a previous
      // disconnect), try to obtain a fresh one using the stored password.
      String? activeToken = token;
      if (activeToken == null && config.adminPassword != null) {
        try {
          final loginClient = http.Client();
          try {
            final response = await loginClient
                .post(
                  Uri.parse('${config.baseUrl}${Constants.apiAuth}/login'),
                  headers: {
                    'Content-Type': 'application/json; charset=UTF-8',
                    'Accept': 'application/json',
                  },
                  body: jsonEncode({'password': config.adminPassword!}),
                )
                .timeout(Constants.startupVerifyTimeout);
            if (response.statusCode >= 200 && response.statusCode < 300) {
              final json = jsonDecode(response.body) as Map<String, dynamic>;
              activeToken = json['token'] as String;
            }
          } finally {
            loginClient.close();
          }
        } catch (_) {
          // Login failed - daemon unreachable or wrong password
        }
      }

      final verified =
          activeToken != null && await _verifyConnection(config, activeToken);
      if (verified) {
        state = ConnectionState(
          config: config,
          token: activeToken,
          isConnected: true,
        );
        _startJwtRefresh();
        _startHealthCheck();
        _updateApiClientToken(activeToken);
        // Refresh data providers now that connection is established
        _refreshDataProviders();
        // Persist the freshly obtained token
        await prefs.setString(_tokenKey, activeToken);
      } else {
        // Token is stale or daemon is unreachable — reset to default
        // disconnected state and clear the persisted config so we don't
        // re-attempt verification of the same dead connection on every
        // app restart. The user can reconnect via the connect screen.
        state = ConnectionState.disconnected(
          config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
        );
        await prefs.remove(_configKey);
        await prefs.remove(_tokenKey);
      }
    }
  }

  /// Check if a remote daemon is reachable before committing to a connection.
  /// Verifies both that the daemon is running and that the persisted token
  /// is still valid by hitting the auth status endpoint.
  Future<bool> _verifyConnection(ConnectionConfig config, String token) async {
    try {
      // First check: is the daemon reachable at all?
      final healthResponse = await http
          .get(Uri.parse('${config.baseUrl}${Constants.apiHealth}'))
          .timeout(Constants.startupVerifyTimeout);
      if (healthResponse.statusCode != 200) return false;

      // Second check: is the persisted token still valid?
      final authResponse = await http
          .get(
            Uri.parse('${config.baseUrl}${Constants.apiAuth}/status'),
            headers: {'Authorization': 'Bearer $token'},
          )
          .timeout(Constants.startupVerifyTimeout);
      return authResponse.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  /// Save current config to SharedPreferences.
  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_configKey, jsonEncode(state.config.toJson()));
    if (state.token != null) {
      await prefs.setString(_tokenKey, state.token!);
    } else {
      await prefs.remove(_tokenKey);
    }
  }

  /// Connect to a remote Tresor daemon by endpoint URL.
  /// Endpoint must be a full URL (e.g. "http://10.0.0.1:8080").
  Future<void> connectRemote({
    required String endpoint,
    String? adminPassword,
  }) async {
    final uri = Uri.parse(endpoint);
    state = ConnectionState.disconnected(
      config: ConnectionConfig(
        host: uri.host,
        port: uri.port,
        useTls: uri.scheme == 'https',
        adminPassword: adminPassword,
        isLocalMode: false,
        endpoint: endpoint,
      ),
    );
    _stopJwtRefresh();
    _stopHealthCheck();
  }

  /// Set the auth token (after successful login).
  Future<void> setToken(String token) async {
    state = state.copyWith(token: token, isConnected: true);
    await _persist();
    _startJwtRefresh();
    _startHealthCheck();
    // Update the cached API client token
    _updateApiClientToken(token);
    // Refresh data providers now that connection is established
    _refreshDataProviders();
  }

  /// Refresh token via the auth service.
  /// Uses a lock so only one refresh runs at a time (prevents 401 storms).
  Future<void> refreshToken() async {
    // Coalesce: if a refresh is already in progress, wait for it instead
    // of spawning a duplicate request.
    if (_refreshLock != null) {
      await _refreshLock!.future;
      return;
    }

    final lock = Completer<void>();
    _refreshLock = lock;
    try {
      final newToken = await _doRefreshToken();
      if (newToken != null) {
        state = state.copyWith(token: newToken);
        await _persist();
        _startJwtRefresh();
        _updateApiClientToken(newToken);
        return;
      }
    } catch (_) {
      // Refresh rejected — token likely fully expired
    }
    // Refresh failed — try re-login before giving up
    try {
      if (!await _tryReLogin()) {
        await disconnect();
      }
    } finally {
      lock.complete();
      _refreshLock = null;
    }
  }

  /// Call the auth refresh endpoint with a direct HTTP client.
  ///
  /// Uses a plain [http.Client] instead of [ApiClient] to avoid recursive
  /// [onAuthError] calls: [ApiClient.onAuthError] calls [refreshToken], so
  /// the refresh request itself must not go through [ApiClient] or it would
  /// deadlock when the endpoint returns 401 (fully expired JWT).
  Future<String?> _doRefreshToken() async {
    final loginClient = http.Client();
    try {
      final baseUrl = state.config.baseUrl;
      final response = await loginClient
          .post(
            Uri.parse('$baseUrl${Constants.apiAuth}/refresh'),
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Accept': 'application/json',
              if (state.token != null)
                'Authorization': 'Bearer ${state.token}',
            },
          )
          .timeout(Constants.apiTimeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return json['token'] as String;
      }
      return null;
    } finally {
      loginClient.close();
    }
  }

  /// Attempt to re-authenticate using the stored admin password.
  /// Returns true if re-login succeeded.
  Future<bool> _tryReLogin() async {
    final password = state.config.adminPassword;
    if (password == null || password.isEmpty) return false;

    final loginClient = http.Client();
    try {
      final response = await loginClient
          .post(
            Uri.parse('${state.config.baseUrl}${Constants.apiAuth}/login'),
            headers: {
              'Content-Type': 'application/json; charset=UTF-8',
              'Accept': 'application/json',
            },
            body: jsonEncode({'password': password}),
          )
          .timeout(Constants.apiTimeout);
      if (response.statusCode >= 200 && response.statusCode < 300) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        final newToken = json['token'] as String;
        state = state.copyWith(token: newToken, isConnected: true);
        await _persist();
        _startJwtRefresh();
        _startHealthCheck();
        _updateApiClientToken(newToken);
        _refreshDataProviders();
        return true;
      }
    } catch (_) {
      // Re-login failed
    } finally {
      loginClient.close();
    }
    return false;
  }

  /// Called when a health check fails. Attempts to re-authenticate before
  /// falling back to a full disconnect.
  Future<void> _handleHealthCheckFailure() async {
    if (_isReconnecting) return;
    _isReconnecting = true;
    try {
      await _tryReLoginOrDisconnect();
    } finally {
      _isReconnecting = false;
    }
  }

  /// Try re-login, falling back to disconnect if it fails.
  Future<void> _tryReLoginOrDisconnect() async {
    if (!await _tryReLogin()) {
      await disconnect();
    }
  }

  /// Public entry point for the reconnect banner. Attempts to re-establish
  /// the connection using stored credentials without leaving the dashboard.
  /// Returns true if reconnection succeeded.
  Future<bool> tryReconnect() async {
    if (_isReconnecting) return false;
    _isReconnecting = true;
    try {
      return await _tryReLogin();
    } finally {
      _isReconnecting = false;
    }
  }

  /// Disconnect and clear token.
  Future<void> disconnect() async {
    _stopJwtRefresh();
    _stopHealthCheck();
    // Stop SSE stream so it doesn't keep polling after disconnect
    try {
      await ref.read(logNotifierProvider.notifier).stopStream();
    } catch (_) {
      // logNotifierProvider may not be available in test context
    }
    state = ConnectionState.disconnected(config: state.config);
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_tokenKey);
  }

  /// Switch to local mode config and connect.
  Future<void> switchToLocal({
    required int port,
    required String adminPassword,
  }) async {
    _stopJwtRefresh();
    _stopHealthCheck();
    // Local mode uses the generated password as the auth token
    state = ConnectionState(
      config: ConnectionConfig(
        host: '127.0.0.1',
        port: port,
        useTls: false,
        adminPassword: adminPassword,
        isLocalMode: true,
      ),
      token: adminPassword,
      isConnected: true,
    );
    await _persist();
    _startHealthCheck();
    // Update the cached API client token and base URL
    _updateApiClientToken(adminPassword);
    // Refresh data providers now that local connection is established
    _refreshDataProviders();
    // No JWT refresh timer for local mode (no JWT tokens)
  }

  /// Switch back to a clean remote-mode default config.
  /// Does NOT copy the current (local) config, which would create a garbage
  /// config pointing to 127.0.0.1:11510 with the local admin password.
  Future<void> switchToRemote() async {
    _stopJwtRefresh();
    _stopHealthCheck();
    state = ConnectionState.disconnected(
      config: const ConnectionConfig(
        host: '127.0.0.1',
        port: 11510,
        isLocalMode: false,
      ),
    );
    await _persist();
  }

  /// Update the base URL for the API client.
  String get baseUrl => state.config.baseUrl;

  /// Start a timer that refreshes the JWT token before it expires.
  /// Refresh every 2 minutes to keep the token alive even with short
  /// server-side expiry windows (e.g. 5-minute tokens).
  void _startJwtRefresh() {
    _stopJwtRefresh();
    _jwtRefreshTimer = Timer.periodic(const Duration(minutes: 2), (_) async {
      if (!state.isConnected) {
        _stopJwtRefresh();
        return;
      }
      // Coalesce: if a refresh is already in progress, skip this tick
      if (_refreshLock != null) return;
      try {
        final token = await _doRefreshToken();
        if (token != null) {
          state = state.copyWith(token: token);
          await _persist();
          _updateApiClientToken(token);
          _startJwtRefresh();
        } else {
          await _tryReLoginOrDisconnect();
        }
      } catch (_) {
        await _tryReLoginOrDisconnect();
      }
    });
  }

  /// Start periodic health checks to detect connection loss.
  void _startHealthCheck() {
    _stopHealthCheck();
    _healthCheckTimer = Timer.periodic(Constants.healthCheckInterval, (
      _,
    ) async {
      if (!state.isConnected) {
        _stopHealthCheck();
        return;
      }
      if (_isReconnecting) return;
      try {
        final response = await http
            .get(Uri.parse('${state.config.baseUrl}${Constants.apiHealth}'))
            .timeout(Constants.apiTimeout);
        if (response.statusCode != 200) {
          await _handleHealthCheckFailure();
        }
      } catch (_) {
        await _handleHealthCheckFailure();
      }
    });
  }

  void _stopJwtRefresh() {
    _jwtRefreshTimer?.cancel();
    _jwtRefreshTimer = null;
  }

  void _stopHealthCheck() {
    _healthCheckTimer?.cancel();
    _healthCheckTimer = null;
  }

  void dispose() {
    _stopJwtRefresh();
    _stopHealthCheck();
    _refreshLock?.completeError(Exception('Disposed'));
    _refreshLock = null;
  }
}
