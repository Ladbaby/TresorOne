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

  /// Fetch model IDs from the downstream provider for a saved downstream.
  /// The server probes the provider's /models endpoints and adds the
  /// discovered IDs to the downstream's `output_model_ids`. Returns the
  /// updated downstream.
  Future<Downstream> fetchModels(String id) async {
    final response = await _client.post(
      '${Constants.apiDownstreams}/$id/fetch-models',
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  /// Fetch model IDs from a provider using raw credentials. Used by the
  /// "new downstream" form to discover models before the downstream is saved.
  /// Returns the list of discovered model IDs.
  ///
  /// [formats] is the API formats the user picked in the form. Sent to the
  /// server so it can choose the correct auth header (Bearer vs x-api-key)
  /// and provider-specific endpoint (e.g. Gemini's `/models` probe).
  /// Optional; old servers ignore it.
  Future<List<String>> fetchModelsForNew({
    required String baseUrl,
    required String apiKey,
    List<String> formats = const [],
  }) async {
    final response = await _client.post(
      Constants.apiFetchModels,
      body: {
        'base_url': baseUrl,
        'api_key': apiKey,
        if (formats.isNotEmpty) 'formats': formats,
      },
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      final ids = (json['model_ids'] as List<dynamic>?) ?? const [];
      return ids.cast<String>();
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  /// Remove a single output_model_id from a saved downstream.
  ///
  /// The server-side endpoint is
  /// `DELETE /api/downstreams/{id}/models/{model_id}` and returns the
  /// updated downstream. We expose it through the service so the
  /// detail view's chip swipe action can keep the model list in sync
  /// without bouncing through the form.
  Future<Downstream> removeModelId(String id, String modelId) async {
    final encoded = Uri.encodeComponent(modelId);
    final response = await _client.delete(
      '${Constants.apiDownstreams}/$id/models/$encoded',
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }
}
