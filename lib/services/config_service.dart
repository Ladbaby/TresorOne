import 'dart:convert';
import 'dart:io';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/runtime_config.dart';

/// Validates a listening host:port, not a connection URL. IPv6 needs brackets.
String? validateBindAddress(String value) {
  final match = RegExp(
    r'^(?:\[([^\]]+)\]|([^:\s/]+|)):(\d+)$',
  ).firstMatch(value);
  if (match == null) return 'Use host:port or [IPv6]:port (no URL scheme).';
  final port = int.tryParse(match.group(3)!);
  if (port == null || port < 1 || port > 65535) {
    return 'Port must be between 1 and 65535.';
  }
  final ipv6 = match.group(1);
  if (ipv6 != null &&
      InternetAddress.tryParse(ipv6)?.type != InternetAddressType.IPv6) {
    return 'Invalid bracketed IPv6 address.';
  }
  final host = match.group(2);
  if (host != null && host.isNotEmpty) {
    final numeric = RegExp(r'^[0-9.]+$').hasMatch(host);
    final validHost = numeric
        ? InternetAddress.tryParse(host)?.type == InternetAddressType.IPv4
        : host
              .replaceFirst(RegExp(r'\.$'), '')
              .split('.')
              .every(
                (label) => RegExp(
                  r'^[a-zA-Z0-9](?:[a-zA-Z0-9-]{0,61}[a-zA-Z0-9])?$',
                ).hasMatch(label),
              );
    if (!validHost) return 'Invalid host name or IPv4 address.';
  }
  return null;
}

/// A field-scoped write. Null omits a field; false, empty key lists and empty
/// passwords/default tabs are explicit values. GET-only flags cannot be sent.
class RuntimeConfigPatch {
  /// Empty means unchanged on the daemon, not reset to a default listener.
  final String? bindAddr;

  /// Empty means unchanged; use an explicit supported mode to change it.
  final String? proxyMode;
  final List<String>? proxyApiKeys;

  /// Empty means unchanged, not reset to the daemon's default log level.
  final String? logLevel;

  /// Unlike proxyMode/logLevel/bindAddr, empty resets the daemon's default tab.
  final String? defaultTab;
  final String? adminPassword;
  final bool? capturePayloads;
  final bool? retryOnEmpty;
  final bool? dashboardIncludeCacheTokens;

  RuntimeConfigPatch({
    this.bindAddr,
    this.proxyMode,
    List<String>? proxyApiKeys,
    this.logLevel,
    this.defaultTab,
    this.adminPassword,
    this.capturePayloads,
    this.retryOnEmpty,
    this.dashboardIncludeCacheTokens,
  }) : proxyApiKeys = proxyApiKeys == null
           ? null
           : List.unmodifiable(proxyApiKeys);

  Map<String, dynamic> toJson() {
    if (bindAddr != null &&
        bindAddr!.isNotEmpty &&
        validateBindAddress(bindAddr!) != null) {
      throw ArgumentError.value(
        bindAddr,
        'bindAddr',
        validateBindAddress(bindAddr!),
      );
    }
    for (final entry in {
      'proxyMode': (proxyMode, ['', 'auto', 'env', 'windows', 'none']),
      'logLevel': (logLevel, ['', 'debug', 'info', 'warn', 'error']),
      'defaultTab': (
        defaultTab,
        [
          '',
          'dashboard',
          'downstreams',
          'aliases',
          'rules',
          'settings',
          'about',
        ],
      ),
    }.entries) {
      final value = entry.value.$1;
      if (value != null && !entry.value.$2.contains(value)) {
        throw ArgumentError.value(value, entry.key);
      }
    }
    return {
      if (bindAddr != null) 'bind_addr': bindAddr,
      if (proxyMode != null) 'proxy_mode': proxyMode,
      if (proxyApiKeys != null) 'proxy_api_keys': proxyApiKeys,
      if (logLevel != null) 'log_level': logLevel,
      if (defaultTab != null) 'default_tab': defaultTab,
      if (adminPassword != null) 'admin_password': adminPassword,
      if (capturePayloads != null) 'capture_payloads': capturePayloads,
      if (retryOnEmpty != null) 'retry_on_empty': retryOnEmpty,
      if (dashboardIncludeCacheTokens != null)
        'dashboard_include_cache_tokens': dashboardIncludeCacheTokens,
    };
  }
}

/// Get and update runtime config, log level.
class ConfigService {
  final ApiClient _client;

  ConfigService(this._client);

  Future<RuntimeConfig> get() async {
    final response = await _client.get(Constants.apiConfig);
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return RuntimeConfig.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Config');
  }

  Future<RuntimeConfig> patch(RuntimeConfigPatch patch) async {
    final body = patch.toJson();
    if (body.isEmpty) {
      throw ArgumentError('A config patch must contain a field');
    }
    final response = await _client.put(Constants.apiConfig, body: body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return RuntimeConfig.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Config');
  }

  Future<String> getLogLevel() async {
    final response = await _client.get(Constants.apiLogLevel);
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return json['level'] as String;
    }
    throw ApiClient.parseError(response, prefix: 'Config');
  }

  Future<String> setLogLevel(String level) async {
    final response = await _client.put(
      Constants.apiLogLevel,
      body: {'level': level},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return json['level'] as String;
    }
    throw ApiClient.parseError(response, prefix: 'Config');
  }

  /// Change the admin password via PUT /api/config.
  Future<RuntimeConfig> changeAdminPassword(String password) =>
      patch(RuntimeConfigPatch(adminPassword: password));
}
