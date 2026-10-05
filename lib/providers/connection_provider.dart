import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../core/secure_storage.dart';
import '../models/connection_config.dart';
import '../models/daemon_version.dart';
import '../services/daemon_version_service.dart';
import '../models/remote_config.dart';
import '../services/auth_service.dart';
import '../services/config_service.dart';
import 'api_client_provider.dart';
import 'log_provider.dart';
import 'downstream_provider.dart';
import 'alias_provider.dart';
import 'rule_provider.dart';
import 'plugin_provider.dart';
import 'config_provider.dart';
import 'remote_connection_history_provider.dart';
import 'stats_provider.dart';
import 'window_visible_provider.dart';

part 'connection_provider.g.dart';

/// Isolated transport for optional version probes; injectable for regressions.
final daemonVersionHttpClientProvider = Provider<http.Client>((ref) {
  final client = http.Client();
  ref.onDispose(client.close);
  return client;
});

/// Result of verifying a remote daemon connection during [ConnectionNotifier.loadPersisted].
///
/// Used to decide whether the persisted password should be retained (transient
/// failure) or deleted (explicit server-side rejection).
sealed class ConnectionVerifyResult {
  const ConnectionVerifyResult();
}

/// Daemon is reachable and the persisted token is valid.
final class ConnectionVerifySuccess extends ConnectionVerifyResult {
  const ConnectionVerifySuccess();
}

/// Daemon health check failed (unreachable, wrong port, network timeout).
/// The password is still valid and should be retained.
final class ConnectionVerifyUnreachable extends ConnectionVerifyResult {
  const ConnectionVerifyUnreachable();
}

/// Daemon returned 401 — the persisted password has been rejected by the
/// server (e.g. admin password was changed server-side). The password
/// should be deleted from secure storage.
final class ConnectionVerifyAuthRejected extends ConnectionVerifyResult {
  const ConnectionVerifyAuthRejected();
}

/// State of the current connection to a Tresor daemon.
class ConnectionState {
  final ConnectionConfig config;
  final String? token;
  final bool isConnected;
  final DaemonVersion daemonVersion;

  /// True while the app is attempting to resume a previously saved
  /// remote connection on startup (network verification in progress).
  final bool isResuming;

  /// True while a reconnect attempt is in flight (either triggered by
  /// the health-check failure handler or by the user clicking the banner's
  /// Reconnect button). The UI watches this so the Reconnect button can
  /// show a spinner + "Reconnecting…" label and disable itself until the
  /// attempt resolves. Also acts as a re-entrancy guard so concurrent
  /// triggers (e.g. auto-reconnect on window focus racing with a manual
  /// click) only fire one network round-trip.
  final bool isReconnecting;

  const ConnectionState({
    required this.config,
    this.token,
    this.daemonVersion = const DaemonVersion(),
    this.isConnected = false,
    this.isResuming = false,
    this.isReconnecting = false,
  });

  /// Factory for a disconnected state.
  factory ConnectionState.disconnected({
    required ConnectionConfig config,
    bool isResuming = false,
    bool isReconnecting = false,
  }) {
    return ConnectionState(
      config: config,
      token: null,
      isConnected: false,
      isResuming: isResuming,
      isReconnecting: isReconnecting,
    );
  }

  /// Factory for a connected state.
  factory ConnectionState.connected({
    required ConnectionConfig config,
    required String token,
    bool isResuming = false,
    bool isReconnecting = false,
  }) {
    return ConnectionState(
      config: config,
      token: token,
      isConnected: true,
      isResuming: isResuming,
      isReconnecting: isReconnecting,
    );
  }

  ConnectionState copyWith({
    ConnectionConfig? config,
    String? token,
    DaemonVersion? daemonVersion,
    bool? isConnected,
    bool? isResuming,
    bool? isReconnecting,
  }) {
    return ConnectionState(
      config: config ?? this.config,
      token: token ?? this.token,
      daemonVersion:
          daemonVersion ??
          (config != null || isConnected == false
              ? const DaemonVersion()
              : this.daemonVersion),
      isConnected: isConnected ?? this.isConnected,
      isResuming: isResuming ?? this.isResuming,
      isReconnecting: isReconnecting ?? this.isReconnecting,
    );
  }
}

@Riverpod(keepAlive: true)
class ConnectionNotifier extends _$ConnectionNotifier {
  static const String _configKey = 'connection_config';
  static const String _tokenKey = 'auth_token';

  Timer? _healthCheckTimer;
  final _secureStorage = SecureStorage();

  /// Get the secure storage key for the current config's admin password.
  String? get _secureStorageKey {
    if (state.config.isLocalMode) return null;
    return state.config.endpoint;
  }

  /// Read admin password from secure storage for the given key.
  ///
  /// Uses [SecureStorage.readWithRetry] to handle transient Android Keystore
  /// unavailability (e.g. after device reboot until first unlock). On those
  /// failure paths, the older one-shot [SecureStorage.read] would return
  /// `null` and the user would be forced to re-enter the password even
  /// though it was still safely stored.
  Future<String?> _readPassword(String key) async {
    return _secureStorage.readWithRetry(key);
  }

  /// Write admin password to secure storage.
  Future<void> _writePassword(String key, String password) async {
    try {
      await _secureStorage.write(key, password);
    } catch (_) {}
  }

  /// Delete admin password from secure storage.
  Future<void> _deletePassword(String key) async {
    try {
      await _secureStorage.delete(key);
    } catch (_) {}
  }

  bool _versionProbeDisposed = false;

  @override
  ConnectionState build() {
    ref.onDispose(() => _versionProbeDisposed = true);
    // Pause the periodic health check while the app is inactive (hidden,
    // minimized, or unfocused), and resume it with an immediate recovery
    // probe when it becomes active again.
    ref.listen<bool>(windowActiveProvider, (prev, active) {
      if (!state.isConnected) return;
      if (!active) {
        _stopHealthCheck();
      } else {
        _startHealthCheck();
        _probeHealthOnce();
      }
    });
    return ConnectionState.disconnected(
      config: const ConnectionConfig(host: '127.0.0.1', port: 11510),
    );
  }

  /// Helper: update the cached API client base URL, silently skipping if unavailable.
  void _updateApiClientBaseUrl(String url) {
    try {
      ref.read(apiClientProvider).setBaseUrl(url);
    } catch (_) {
      // apiClientProvider not available in test context
    }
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
  int _versionProbeGeneration = 0;

  /// Optional metadata only. Use an isolated client so a failed version probe
  /// cannot invoke the shared client's 401-disconnect callback.
  Future<void> refreshDaemonVersion() async {
    if (_versionProbeDisposed || !state.isConnected) return;
    final generation = ++_versionProbeGeneration;
    final config = state.config;
    final token = state.token;
    state = state.copyWith(daemonVersion: const DaemonVersion());
    final client = ApiClient(
      client: ref.read(daemonVersionHttpClientProvider),
      baseUrl: config.baseUrl,
      token: token,
      timeout: Constants.apiTimeout,
    );
    final version = await DaemonVersionService(client).fetch();
    if (_versionProbeDisposed || generation != _versionProbeGeneration) return;
    if (!state.isConnected ||
        !identical(state.config, config) ||
        state.token != token)
      return;
    state = state.copyWith(daemonVersion: version);
  }

  void _refreshDataProviders() {
    unawaited(refreshDaemonVersion());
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
        ref.read(statsProvider.notifier).refresh();
      } catch (_) {}
      try {
        ref.read(runtimeConfigNotifierProvider.notifier).refresh();
      } catch (_) {}
    });
  }

  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final configJson = prefs.getString(_configKey);
    final legacyToken = prefs.getString(_tokenKey);

    if (configJson != null) {
      final json = jsonDecode(configJson) as Map<String, dynamic>;
      var config = ConnectionConfig.fromJson(json);

      // Legacy migration: if old JSON contained admin_password, move it
      // to secure storage so future loads use the secure path.
      final legacyPassword = json['admin_password'] as String?;
      if (legacyPassword != null && !config.isLocalMode) {
        await _writePassword(config.baseUrl, legacyPassword);
        await prefs.remove(_tokenKey);
        // Re-persist config without admin_password
        await prefs.setString(
          _configKey,
          jsonEncode(config.toJsonForStorage()),
        );
      }

      // For local mode, skip verification - the local daemon lifecycle
      // is managed by LocalModeNotifier, which handles health checks.
      if (config.isLocalMode) {
        // Local mode: password is in the config JSON or legacy token
        final password = config.adminPassword ?? legacyToken;
        state = ConnectionState(
          config: config,
          token: password,
          isConnected: password != null,
        );
        if (password != null) {
          _startHealthCheck();
          _updateApiClientBaseUrl(config.baseUrl);
          _updateApiClientToken(password);
          _refreshDataProviders();
        }
        return;
      }

      // Remote mode: signal to UI that we're attempting to resume
      // a connection (network verification may take time on slow networks).
      state = state.copyWith(isResuming: true);

      // Remote mode: get password from secure storage, with fallbacks
      String? password = config.adminPassword;

      // If not in config JSON, try secure storage
      password ??= await _readPassword(config.baseUrl);

      // If still not found, try legacy token (Tresor uses password as token)
      if (password == null && legacyToken != null) {
        password = legacyToken;
        // Migrate legacy token to secure storage
        await _writePassword(config.baseUrl, password);
        // Clean up legacy plain-text token from prefs
        await prefs.remove(_tokenKey);
      }

      // Update config with the password from secure storage
      if (password != null && config.adminPassword == null) {
        config = config.copyWith(adminPassword: password);
      }

      // Verify the connection. The result tells us whether the failure (if
      // any) is transient (retain password) or an explicit 401 from the
      // server (delete password). See [ConnectionVerifyResult].
      final verifyResult = password != null
          ? await _verifyConnection(config, password)
          : const ConnectionVerifyUnreachable();
      if (verifyResult is ConnectionVerifySuccess && password != null) {
        // Update the cached API client with remote base URL and token
        _updateApiClientBaseUrl(config.baseUrl);
        _updateApiClientToken(password);
        state = ConnectionState(
          config: config,
          token: password,
          isConnected: true,
          isResuming: false,
        );
        _startHealthCheck();
        _refreshDataProviders();
        // Clean up legacy token if it was used
        if (legacyToken != null) {
          await prefs.remove(_tokenKey);
        }
      } else {
        // A transient startup failure must retain the remote retry target:
        // tray activation calls tryReconnect even on the connect screen.
        // A rejected/missing credential is not an automatic retry target.
        final canRetry =
            verifyResult is ConnectionVerifyUnreachable &&
            password != null &&
            password.isNotEmpty;
        state = ConnectionState.disconnected(
          config: canRetry
              ? config
              : const ConnectionConfig(host: '127.0.0.1', port: 11510),
          isResuming: false,
        );
        if (canRetry) {
          _updateApiClientBaseUrl(config.baseUrl);
          try {
            ref.read(apiClientProvider).setToken(null);
          } catch (_) {
            // ApiClient may be unavailable in isolated provider tests.
          }
        } else {
          await prefs.remove(_configKey);
        }
        await prefs.remove(_tokenKey);
        if (config.endpoint != null &&
            verifyResult is ConnectionVerifyAuthRejected) {
          // Server explicitly rejected the persisted password (HTTP 401).
          // It was likely changed server-side, so discard the local copy.
          await _deletePassword(config.endpoint!);
        }
        // For ConnectionVerifyUnreachable (daemon down, timeout, etc.) the
        // password is intentionally retained so the user can reconnect once
        // the daemon is reachable again. This is critical on Android where
        // a cold-start timeout should not permanently wipe the password.
      }
    }
  }

  /// Check if a remote daemon is reachable before committing to a connection.
  ///
  /// Returns a [ConnectionVerifyResult] that distinguishes:
  /// - **Success**: daemon reachable, token still valid
  /// - **Unreachable**: daemon down, network timeout, or other transient
  ///   error — the persisted password should be retained
  /// - **AuthRejected**: server returned 401 on `/api/auth/status` — the
  ///   persisted password has been rejected and should be deleted
  ///
  /// For non-TLS endpoints, the auth check is skipped to avoid sending the
  /// token over plain HTTP; only the health endpoint is consulted.
  Future<ConnectionVerifyResult> _verifyConnection(
    ConnectionConfig config,
    String token,
  ) async {
    // First check: is the daemon reachable at all?
    try {
      final healthResponse = await http
          .get(Uri.parse('${config.baseUrl}${Constants.apiHealth}'))
          .timeout(Constants.startupVerifyTimeout);
      if (healthResponse.statusCode != 200) {
        return const ConnectionVerifyUnreachable();
      }
    } catch (_) {
      return const ConnectionVerifyUnreachable();
    }

    // Second check: is the persisted token still valid?
    // Skip for non-TLS endpoints to avoid sending token over plain HTTP.
    if (!config.useTls) {
      return const ConnectionVerifySuccess();
    }

    final apiClient = ApiClient(
      client: http.Client(),
      baseUrl: config.baseUrl,
      token: token,
      timeout: Constants.startupVerifyTimeout,
    );
    try {
      final authService = AuthService(apiClient);
      final statusResult = await authService.checkAuthStatusWithResult();
      return switch (statusResult) {
        AuthStatusOk() => const ConnectionVerifySuccess(),
        AuthStatusUnauthorized() => const ConnectionVerifyAuthRejected(),
        AuthStatusError() => const ConnectionVerifyUnreachable(),
      };
    } finally {
      apiClient.dispose();
    }
  }

  /// Save current config to SharedPreferences (without password for remote).
  /// Admin password for remote mode is stored via secure storage.
  /// Local mode password remains in config JSON (auto-generated, low risk).
  Future<void> _persist() async {
    final prefs = await SharedPreferences.getInstance();
    // For remote mode, exclude password from JSON (stored in secure storage)
    // For local mode, include password in JSON (auto-generated, low risk)
    final json = state.config.isLocalMode
        ? state.config.toJson()
        : state.config.toJsonForStorage();
    await prefs.setString(_configKey, jsonEncode(json));

    // Store admin password in secure storage for remote mode
    if (!state.config.isLocalMode && state.config.adminPassword != null) {
      await _writePassword(state.config.baseUrl, state.config.adminPassword!);
    }
  }

  /// Connect to a remote Tresor daemon by endpoint URL.
  /// Endpoint must be a full URL (e.g. "http://10.0.0.1:8080").
  Future<void> connectRemote({
    required String endpoint,
    String? adminPassword,
  }) async {
    final config = ConnectionConfig.remote(
      endpoint: endpoint,
      adminPassword: adminPassword,
    );
    state = ConnectionState.disconnected(config: config);
    _stopHealthCheck();
  }

  /// Full remote connection flow: set config, login, save to history.
  /// Combines [connectRemote], API client setup, [AuthService.login],
  /// [setToken], and remote history update into a single call.
  Future<void> connectAndLogin({
    required String endpoint,
    String? adminPassword,
  }) async {
    // Step 1: Set connection config
    await connectRemote(endpoint: endpoint, adminPassword: adminPassword);

    // Step 2: Update API client base URL and clear stale token
    final conn = state;
    _updateApiClientBaseUrl(conn.config.baseUrl);
    try {
      ref.read(apiClientProvider).setToken(null);
    } catch (_) {
      // apiClientProvider not available in test context
    }

    // Step 2.5: If no password provided, try reading from secure storage
    var password = adminPassword;
    if (password == null || password.isEmpty) {
      password = await _readPassword(endpoint);
      if (password != null) {
        state = state.copyWith(
          config: state.config.copyWith(adminPassword: password),
        );
      }
    }

    // Step 3: Attempt login if password available
    if (password != null && password.isNotEmpty) {
      final client = ref.read(apiClientProvider);
      final authService = AuthService(client);
      try {
        final token = await authService.login(password);
        // Login was performed with the shared ApiClient, so the token
        // is already set on the client. Update connection state directly.
        state = state.copyWith(token: token, isConnected: true);
        await _persist();
        _startHealthCheck();
        _refreshDataProviders();
        // Write password to secure storage
        await _writePassword(endpoint, password);
      } catch (e) {
        rethrow;
      }
    }

    // Step 4: Save to known remotes (with the password actually used)
    final remote = RemoteConfig(endpoint: endpoint, adminPassword: password);
    await ref
        .read(remoteConnectionHistoryProvider.notifier)
        .addOrUpdate(remote);
  }

  /// Set the auth token (after successful login).
  Future<void> setToken(String token) async {
    state = state.copyWith(token: token, isConnected: true);
    await _persist();
    _startHealthCheck();
    // Update the cached API client token
    _updateApiClientToken(token);
    // Refresh data providers now that connection is established
    _refreshDataProviders();
  }

  /// Disconnect and clear token and cookies.
  /// Does NOT delete the admin password from secure storage — the user may
  /// want to reconnect to the same remote later. Password is only deleted
  /// when a known remote is explicitly removed from history.
  Future<void> disconnect() async {
    _stopHealthCheck();
    // Clear the cached API client token
    try {
      ref.read(apiClientProvider).setToken(null);
    } catch (_) {}
    // Clear cookies so the next connect starts with a clean session.
    try {
      await ref.read(apiClientProvider).clearCookies();
    } catch (_) {}
    // Stop SSE stream so it doesn't keep polling after disconnect
    try {
      await ref.read(logNotifierProvider.notifier).stopStream();
    } catch (_) {
      // logNotifierProvider may not be available in test context
    }
    // Clean up legacy plain-text token
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_tokenKey);
    } catch (_) {}
    state = ConnectionState.disconnected(config: state.config);
  }

  /// Switch to local mode config and connect.
  Future<void> switchToLocal({
    required int port,
    required String adminPassword,
  }) async {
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
    // Update the cached API client with base URL and token
    _updateApiClientBaseUrl(state.config.baseUrl);
    _updateApiClientToken(adminPassword);
    // Refresh data providers now that local connection is established
    _refreshDataProviders();
  }

  /// Switch back to a clean remote-mode default config.
  /// Does NOT copy the current (local) config, which would create a garbage
  /// config pointing to 127.0.0.1:11510 with the local admin password.
  Future<void> switchToRemote() async {
    _stopHealthCheck();
    // Remove old remote password from secure storage before switching
    if (!state.config.isLocalMode && state.config.endpoint != null) {
      await _deletePassword(state.config.endpoint!);
    }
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

  /// Start periodic health checks to detect connection loss.
  void _startHealthCheck() {
    _stopHealthCheck();
    _healthCheckTimer = Timer.periodic(Constants.healthCheckInterval, (
      _,
    ) async {
      if (!ref.read(windowActiveProvider)) return;
      if (!state.isConnected) {
        _stopHealthCheck();
        return;
      }
      if (state.isReconnecting) return;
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

  void _stopHealthCheck() {
    _healthCheckTimer?.cancel();
    _healthCheckTimer = null;
  }

  /// One-shot health probe, used when the app becomes active again.
  ///
  /// While the app is inactive the periodic timer is paused, so a dropped
  /// connection remains marked `isConnected`. This probe validates immediately
  /// on activation and runs the normal recovery path on failure.
  void _probeHealthOnce() {
    Future.microtask(() async {
      if (!ref.read(windowActiveProvider) ||
          !state.isConnected ||
          state.isReconnecting) {
        return;
      }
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

  /// Called when a health check fails. Attempts to re-authenticate before
  /// falling back to a full disconnect. Uses a re-entrancy guard because
  /// [disconnect] also calls [disconnect] on data providers, which can
  /// trigger the health check's error path again.
  Future<void> _handleHealthCheckFailure() async {
    if (state.isReconnecting) return;
    state = state.copyWith(isReconnecting: true);
    try {
      if (!await _tryReLogin()) {
        await disconnect();
      }
    } finally {
      state = state.copyWith(isReconnecting: false);
    }
  }

  /// Public entry point for the reconnect banner. Attempts to re-establish
  /// the connection using stored credentials without leaving the dashboard.
  /// Returns true if reconnection succeeded.
  Future<bool> tryReconnect() async {
    if (state.isReconnecting || state.isResuming) return false;
    state = state.copyWith(isReconnecting: true);
    try {
      return await _tryReLogin();
    } finally {
      state = state.copyWith(isReconnecting: false);
    }
  }

  /// Change the admin password on the server and re-authenticate.
  /// Updates the server-side password via ConfigService, then logs in
  /// with the new password so the session remains active.
  Future<void> changeAdminPassword(String newPassword) async {
    // Step 1: Change the server-side password
    final client = ref.read(apiClientProvider);
    final configService = ConfigService(client);
    await configService.changeAdminPassword(newPassword);

    // Step 2: Re-authenticate with the new password
    // Clear the old token on ApiClient first to avoid triggering 401 retry
    // (which would call disconnect() and disrupt the flow).
    client.setToken(null);
    final authService = AuthService(client);
    final token = await authService.login(newPassword);
    // Re-set the ApiClient token for subsequent requests
    client.setToken(token);

    // Step 3: Update local state - new token + updated config
    final updatedConfig = state.config.copyWith(adminPassword: newPassword);
    state = ConnectionState(
      config: updatedConfig,
      token: token,
      isConnected: true,
    );
    // Update password in secure storage
    final key = _secureStorageKey;
    if (key != null) {
      await _writePassword(key, newPassword);
    }
    await _persist();
    _startHealthCheck();
    _updateApiClientToken(token);
    _refreshDataProviders();
  }

  /// Re-authenticate using the stored admin password.
  ///
  /// Tresor v0.4.4+ uses cookie-based auth; the password itself is used as
  /// the Bearer token (backwards-compat mode). Returns true if re-login and
  /// token verification succeeded.
  Future<bool> _tryReLogin() async {
    final password = state.config.adminPassword;
    if (password == null || password.isEmpty) return false;

    // Use AuthService with the configured ApiClient for proper timeout,
    // TLS, and error handling instead of bare http.Client().
    AuthService? authService;
    try {
      authService = AuthService(ref.read(apiClientProvider));
    } catch (_) {
      // apiClientProvider not available in test context
      return false;
    }

    try {
      final token = await authService.login(password);
      state = state.copyWith(token: token, isConnected: true);
      await _persist();
      _startHealthCheck();
      _updateApiClientToken(token);
      _refreshDataProviders();
      return true;
    } catch (_) {
      // Re-login failed
    }
    return false;
  }

  void dispose() {
    _stopHealthCheck();
  }
}
