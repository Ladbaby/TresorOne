import 'dart:convert';

import 'package:http/http.dart' as http;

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
    throw _parseError(response);
  }

  Future<RuntimeConfig> update(RuntimeConfig config) async {
    final body = <String, dynamic>{
      'proxy_mode': config.proxyMode,
      if (config.proxyApiKeys.isNotEmpty) 'proxy_api_keys': config.proxyApiKeys,
      'default_tab': config.defaultTab,
      if (config.logLevel.isNotEmpty) 'log_level': config.logLevel,
    };
    final response = await _client.put(Constants.apiConfig, body: body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return RuntimeConfig.fromJson(json);
    }
    throw _parseError(response);
  }

  Future<String> getLogLevel() async {
    final response = await _client.get(Constants.apiLogLevel);
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return json['level'] as String;
    }
    throw _parseError(response);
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
    return Exception('Config error: $message');
  }
}
