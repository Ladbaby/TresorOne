import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/runtime_config.dart';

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

  Future<RuntimeConfig> update(RuntimeConfig config) async {
    final body = <String, dynamic>{
      'proxy_mode': config.proxyMode,
      if (config.proxyApiKeys.isNotEmpty) 'proxy_api_keys': config.proxyApiKeys,
      if (config.logLevel != null) 'log_level': config.logLevel,
      'capture_payloads': config.capturePayloads,
      'retry_on_empty': config.retryOnEmpty,
    };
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
  Future<RuntimeConfig> changeAdminPassword(String password) async {
    final response = await _client.put(
      Constants.apiConfig,
      body: {'admin_password': password},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return RuntimeConfig.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Config');
  }
}
