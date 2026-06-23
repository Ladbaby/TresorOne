import 'dart:convert';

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
    throw ApiClient.parseError(response, prefix: 'Plugin');
  }
}
