import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/runtime_config.dart';

/// A field-scoped write. Null omits a field; false, empty key lists and empty
/// passwords/default tabs are explicit values. GET-only flags cannot be sent.
class RuntimeConfigPatch {
  final String? proxyMode;
  final List<String>? proxyApiKeys;
  final String? logLevel;
  final String? defaultTab;
  final String? adminPassword;
  final bool? capturePayloads;
  final bool? retryOnEmpty;

  RuntimeConfigPatch({
    this.proxyMode,
    List<String>? proxyApiKeys,
    this.logLevel,
    this.defaultTab,
    this.adminPassword,
    this.capturePayloads,
    this.retryOnEmpty,
  }) : proxyApiKeys = proxyApiKeys == null
           ? null
           : List.unmodifiable(proxyApiKeys);

  Map<String, dynamic> toJson() {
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
      if (proxyMode != null) 'proxy_mode': proxyMode,
      if (proxyApiKeys != null) 'proxy_api_keys': proxyApiKeys,
      if (logLevel != null) 'log_level': logLevel,
      if (defaultTab != null) 'default_tab': defaultTab,
      if (adminPassword != null) 'admin_password': adminPassword,
      if (capturePayloads != null) 'capture_payloads': capturePayloads,
      if (retryOnEmpty != null) 'retry_on_empty': retryOnEmpty,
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
