import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/rule.dart';

/// CRUD operations for rules.
class RuleService {
  final ApiClient _client;

  RuleService(this._client);

  Future<List<Rule>> list() async {
    final response = await _client.get(Constants.apiRules);
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list.map((j) => Rule.fromJson(j as Map<String, dynamic>)).toList();
    }
    throw ApiClient.parseError(response, prefix: 'Rule');
  }

  Future<Rule> get(String id) async {
    final response = await _client.get('${Constants.apiRules}/$id');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Rule.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Rule');
  }

  Future<Rule> create(Rule rule) async {
    // Don't include `created_at`: the server assigns it server-side, and
    // Dart's `toIso8601String()` produces a local-time string the Go
    // server's strict time parser can't always handle.
    final response = await _client.post(
      Constants.apiRules,
      body: {
        'name': rule.name,
        'pattern_path': rule.patternPath,
        if (rule.patternModel != null) 'pattern_model': rule.patternModel,
        'match_format': rule.matchFormat,
        'match_downstream_format': rule.matchDownstreamFormat,
        'match_downstreams': rule.matchDownstreams,
        'pipeline_config': rule.pipelineConfig,
        'is_enabled': rule.isEnabled,
      },
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Rule.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Rule');
  }

  Future<Rule> update(Rule rule) async {
    final body = <String, dynamic>{
      'name': rule.name,
      'pattern_path': rule.patternPath,
      if (rule.patternModel != null) 'pattern_model': rule.patternModel,
      'match_format': rule.matchFormat,
      'match_downstream_format': rule.matchDownstreamFormat,
      'match_downstreams': rule.matchDownstreams,
      'pipeline_config': rule.pipelineConfig,
      'is_enabled': rule.isEnabled,
    };
    final response = await _client.put(
      '${Constants.apiRules}/${rule.id}',
      body: body,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Rule.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Rule');
  }

  Future<void> delete(String id) async {
    final response = await _client.delete('${Constants.apiRules}/$id');
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw ApiClient.parseError(response, prefix: 'Rule');
    }
  }

  /// Toggle enabled/disabled state.
  Future<Rule> setEnabled(String id, bool enabled) async {
    final response = await _client.put(
      '${Constants.apiRules}/$id',
      body: {'is_enabled': enabled},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Rule.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Rule');
  }
}
