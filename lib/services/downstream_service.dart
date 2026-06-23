import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/downstream.dart';

/// CRUD operations for downstreams.
class DownstreamService {
  final ApiClient _client;

  DownstreamService(this._client);

  Future<List<Downstream>> list() async {
    final response = await _client.get(Constants.apiDownstreams);
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list
          .map((j) => Downstream.fromJson(j as Map<String, dynamic>))
          .toList();
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  Future<Downstream> get(String id) async {
    final response = await _client.get('${Constants.apiDownstreams}/$id');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  Future<Downstream> create(Downstream downstream) async {
    final response = await _client.post(
      Constants.apiDownstreams,
      body: downstream.toJson(),
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  Future<Downstream> update(Downstream downstream) async {
    final body = <String, dynamic>{
      'name': downstream.name,
      'base_url': downstream.baseUrl,
      'api_formats': downstream.apiFormats,
      'output_model_ids': downstream.outputModelIds,
      if (downstream.apiKey != null) 'api_key': downstream.apiKey,
    };
    final response = await _client.put(
      '${Constants.apiDownstreams}/${downstream.id}',
      body: body,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  Future<void> delete(String id) async {
    final response = await _client.delete('${Constants.apiDownstreams}/$id');
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw ApiClient.parseError(response, prefix: 'Downstream');
    }
  }
}
