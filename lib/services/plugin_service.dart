import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/plugin.dart';

/// List available plugins.
class PluginService {
  final ApiClient _client;

  PluginService(this._client);

  Future<List<Plugin>> list() async {
    final response = await _client.get(Constants.apiPlugins);
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list
          .map((j) => Plugin.fromJson(j as Map<String, dynamic>))
          .toList();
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
    return Exception('Plugin error: $message');
  }
}
