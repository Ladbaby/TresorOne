import 'dart:convert';

import 'package:http/http.dart' as http;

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
    throw _parseError(response);
  }

  Future<Rule> get(String id) async {
    final response = await _client.get('${Constants.apiRules}/$id');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Rule.fromJson(json);
    }
    throw _parseError(response);
  }

  Future<Rule> create(Rule rule) async {
    final response = await _client.post(
      Constants.apiRules,
      body: rule.toJson(),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Rule.fromJson(json);
    }
    throw _parseError(response);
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
    throw _parseError(response);
  }

  Future<void> delete(String id) async {
    final response = await _client.delete('${Constants.apiRules}/$id');
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw _parseError(response);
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
    return Exception('Rule error: $message');
  }
}
