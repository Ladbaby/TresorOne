import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/alias.dart';

/// CRUD + activate + reorder operations for aliases.
class AliasService {
  final ApiClient _client;

  AliasService(this._client);

  /// List aliases grouped by input model ID.
  Future<List<AliasGroup>> listGroups() async {
    final response = await _client.get(Constants.apiAliases);
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list
          .map((j) => AliasGroup.fromJson(j as Map<String, dynamic>))
          .toList();
    }
    throw ApiClient.parseError(response, prefix: 'Alias');
  }

  Future<Alias> get(String id) async {
    final response = await _client.get('${Constants.apiAliases}/$id');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Alias.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Alias');
  }

  Future<Alias> create(Alias alias) async {
    // Don't include `created_at`: the server assigns it server-side, and
    // Dart's `toIso8601String()` produces a local-time string the Go
    // server's strict time parser can't always handle.
    final body = <String, dynamic>{
      'input_model_id': alias.inputModelId,
      'downstream_id': alias.downstreamId,
      if (alias.downstreamName != null) 'downstream_name': alias.downstreamName,
      'output_model_id': alias.outputModelId,
      'api_formats': alias.apiFormats,
      'is_regex': alias.isRegex,
    };
    final response = await _client.post(Constants.apiAliases, body: body);
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Alias.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Alias');
  }

  Future<Alias> update(Alias alias) async {
    // The form-driven update flow only mutates per-option fields
    // (downstream, output model, regex flag). The group-level announced
    // names are managed exclusively by [updateAnnouncedNames] so the
    // per-option edit form never accidentally wipes them out.
    final body = <String, dynamic>{
      'input_model_id': alias.inputModelId,
      'downstream_id': alias.downstreamId,
      'output_model_id': alias.outputModelId,
      'is_regex': alias.isRegex,
    };
    final response = await _client.put(
      '${Constants.apiAliases}/${alias.id}',
      body: body,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Alias.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Alias');
  }

  /// Update only the announced names on a regex alias group.
  ///
  /// The daemon stores announced_names at the group level (every sibling
  /// row carries the same value), so the path is just the first option's
  /// id — the daemon propagates the change to the rest of the group.
  Future<Alias> updateAnnouncedNames({
    required String optionId,
    required String inputModelId,
    required String downstreamId,
    required String outputModelId,
    required bool isRegex,
    required List<String> announcedNames,
  }) async {
    final body = <String, dynamic>{
      'input_model_id': inputModelId,
      'downstream_id': downstreamId,
      'output_model_id': outputModelId,
      'is_regex': isRegex,
      'announced_names': announcedNames,
    };
    final response = await _client.put(
      '${Constants.apiAliases}/$optionId',
      body: body,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Alias.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Alias');
  }

  Future<void> delete(String id) async {
    final response = await _client.delete('${Constants.apiAliases}/$id');
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw ApiClient.parseError(response, prefix: 'Alias');
    }
  }

  /// Activate an alias (makes it the active option for its group).
  Future<Alias> activate(String id) async {
    final response = await _client.put('${Constants.apiAliases}/$id/activate');
    if (response.statusCode >= 200 && response.statusCode < 300) {
      if (response.body.isNotEmpty) {
        final json = jsonDecode(response.body) as Map<String, dynamic>;
        return Alias.fromJson(json);
      }
      throw Exception('Activate returned no body');
    }
    throw ApiClient.parseError(response, prefix: 'Alias');
  }

  /// Reorder groups by providing a list of input model IDs in desired order.
  Future<void> reorderGroups(List<String> order) async {
    final response = await _client.post(
      '${Constants.apiAliases}/reorder',
      body: {'order': order},
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw ApiClient.parseError(response, prefix: 'Alias');
    }
  }

  /// Update routing policy and/or the complete ordered list of option IDs.
  Future<AliasGroup> updateGroup(
    String inputModelId, {
    AliasRouteMode? routeMode,
    List<String>? optionOrder,
  }) async {
    final response = await _client.put(
      '${Constants.apiAliases}/group/${Uri.encodeComponent(inputModelId)}',
      body: {
        if (routeMode != null) 'route_mode': routeMode.apiValue,
        if (optionOrder != null) 'option_order': optionOrder,
      },
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return AliasGroup.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw ApiClient.parseError(response, prefix: 'Alias');
  }

  /// Delete all aliases in a group.
  Future<void> deleteGroup(String inputModelId) async {
    final response = await _client.delete(
      '${Constants.apiAliases}/group/$inputModelId',
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw ApiClient.parseError(response, prefix: 'Alias');
    }
  }
}
