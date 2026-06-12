import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../models/connection_config.dart';
import '../services/auth_service.dart';
import 'api_client_provider.dart';
import 'log_provider.dart';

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

      final verified = activeToken != null && await _verifyConnection(config, activeToken);
      if (verified) {
        state = ConnectionState(
          config: config,
          token: activeToken,
          isConnected: true,
        );
        _startJwtRefresh();
        _startHealthCheck();
        _updateApiClientToken(activeToken);
        // Persist the freshly obtained token
        await prefs.setString(_tokenKey, activeToken);
      } else {
        // Token is stale or daemon is unreachable - disconnect
        state = ConnectionState.disconnected(config: config);
        // Clean up the stale persisted token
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
          .get(
            Uri.parse('${config.baseUrl}${Constants.apiHealth}'),
          )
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

    _refreshLock = Completer<void>();
    try {
      final client = ref.read(apiClientProvider);
      final newToken = await AuthService(client).refreshToken();
      state = state.copyWith(token: newToken);
      await _persist();
      _startJwtRefresh();
      // Update the cached API client token
      _updateApiClientToken(newToken);
    } catch (_) {
      // Refresh failed — disconnect
      await disconnect();
    } finally {
      _refreshLock!.complete();
      _refreshLock = null;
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
    // No JWT refresh timer for local mode (no JWT tokens)
  }

  /// Switch back to remote mode config.
  Future<void> switchToRemote() async {
    _stopJwtRefresh();
    _stopHealthCheck();
    state = ConnectionState.disconnected(
      config: ConnectionConfig(
        host: state.config.host,
        port: state.config.port,
        useTls: state.config.useTls,
        adminPassword: state.config.adminPassword,
        isLocalMode: false,
        endpoint: state.config.endpoint,
      ),
    );
    await _persist();
  }

  /// Update the base URL for the API client.
  String get baseUrl => state.config.baseUrl;

  /// Start a timer that refreshes the JWT token before it expires.
  /// JWTs typically last 24h; we refresh at half-life.
  void _startJwtRefresh() {
    _stopJwtRefresh();
    _jwtRefreshTimer = Timer.periodic(const Duration(hours: 12), (_) async {
      if (!state.isConnected) {
        _stopJwtRefresh();
        return;
      }
      // Coalesce: if a refresh is already in progress, skip this tick
      if (_refreshLock != null) return;
      try {
        final client = ref.read(apiClientProvider);
        final token = await AuthService(client).refreshToken();
        state = state.copyWith(token: token);
        await _persist();
        // Update the cached API client token
        _updateApiClientToken(token);
        // Restart timer for the new token
        _startJwtRefresh();
      } catch (_) {
        // If refresh fails, disconnect — user needs to re-auth
        await disconnect();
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
      try {
        final response = await http.get(
          Uri.parse('${state.config.baseUrl}${Constants.apiHealth}'),
        );
        if (response.statusCode != 200) {
          // Server unreachable — disconnect
          await disconnect();
        }
      } catch (_) {
        // Network error — disconnect
        await disconnect();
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
