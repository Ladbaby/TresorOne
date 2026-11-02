import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/downstream.dart';
import '../models/downstream_oauth.dart';
import '../core/extra_headers.dart';

/// Matches the daemon's relative-path rules. Empty values are invalid on the
/// wire; editors may interpret blank fields as removing a map entry instead.
String? validateFormatPath(String path) {
  if (!path.startsWith('/') ||
      path.startsWith('//') ||
      RegExp(r'[\x00-\x1f\x7f]').hasMatch(path) ||
      RegExp(r'%(?![0-9a-fA-F]{2})').hasMatch(path) ||
      Uri.tryParse(path) == null ||
      Uri.parse(path).isAbsolute) {
    return 'Use a nonempty relative request path starting with /, not // or an absolute URL.';
  }
  return null;
}

/// Explicit secret write intent. A mask is read-back state, never a new value.
sealed class SecretIntent {
  const SecretIntent();

  const factory SecretIntent.preserve() = PreserveSecret;
  const factory SecretIntent.change(String value) = ChangeSecret;
  const factory SecretIntent.clear() = ClearSecret;
}

class PreserveSecret extends SecretIntent {
  const PreserveSecret();
}

class ChangeSecret extends SecretIntent {
  final String value;
  const ChangeSecret(this.value);
}

class ClearSecret extends SecretIntent {
  const ClearSecret();
}

/// CRUD operations for downstreams.
class DownstreamService {
  // Allows the daemon's 15-second Codex manifest probe plus token resolution.
  // This bounds client waiting only; HTTP cancellation is not yet supported.
  static const modelDiscoveryTimeout = Duration(seconds: 30);

  // Login start may perform OIDC discovery or a device-authorization request.
  // Bound waiting without changing CRUD/status defaults. As with discovery,
  // timing out does not cancel daemon-side login; status/disconnect remain usable.
  static const oauthStartTimeout = Duration(seconds: 30);

  final ApiClient _client;

  DownstreamService(this._client);

  /// One wire contract for intentional static-key writes in every CRUD path.
  /// Raw unsaved model discovery deliberately does not use this serializer.
  ///
  /// The daemon replaces a non-nil `auth` block wholesale, so a key write that
  /// carried only `{type, api_key}` would drop the row's `extra_headers` (declared
  /// request headers, which apply to api_key rows too). [preserveFrom] is the
  /// current auth block for an existing row; fields this method does not
  /// understand are carried over verbatim rather than silently cleared.
  static Map<String, dynamic> _apiKeyFields(
    String key, {
    DownstreamAuth? preserveFrom,
  }) {
    if (key == Constants.maskedApiKey) {
      throw ArgumentError('A masked API key cannot be saved as a new secret.');
    }
    final fields = <String, dynamic>{
      if (preserveFrom != null) ...preserveFrom.toJson(),
      ...DownstreamAuth.apiKey(key).toJson(),
    };
    return {'auth': fields};
  }

  /// Starts daemon-managed login using the saved recipe, with no request body.
  Future<DownstreamOAuth> startOAuth(String id) async {
    final response = await _client.post(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}/oauth/start',
      timeout: oauthStartTimeout,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return DownstreamOAuth.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw ApiClient.parseError(response, prefix: 'Provider OAuth');
  }

  Future<DownstreamOAuth> oauthStatus(String id) async {
    final response = await _client.get(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}/oauth-status',
    );
    if (response.statusCode == 200) {
      return DownstreamOAuth.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw ApiClient.parseError(response, prefix: 'Provider OAuth');
  }

  /// Disconnect also cancels pending login and reverts auth to API-key mode.
  Future<void> disconnectOAuth(String id) async {
    final response = await _client.delete(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}/oauth',
    );
    if (response.statusCode < 200 || response.statusCode >= 300) {
      throw ApiClient.parseError(response, prefix: 'Provider OAuth');
    }
  }

  Future<List<Downstream>> list() async {
    final response = await _client.get(Constants.apiDownstreams);
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      final out = <Downstream>[];
      for (final item in list) {
        final ds = Downstream.fromJsonSafe(item as Map<String, dynamic>);
        if (ds != null) out.add(ds);
      }
      return out;
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  Future<Downstream> get(String id) async {
    final response = await _client.get(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}',
    );
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  /// Creation uses the daemon's enabled default. Disable only after creation
  /// with [setEnabled]; POST ignores disabled intent in the audited daemon.
  Future<Downstream> create(Downstream downstream) async {
    if (!downstream.isEnabled) {
      throw ArgumentError(
        'Downstreams are created enabled. Create first, then disable the '
        'saved provider using the availability toggle.',
      );
    }
    final credentials = <String, dynamic>{};
    final auth = downstream.auth;
    final key = downstream.apiKey;
    if (auth != null || key != null) {
      if (auth == null || auth.type == 'api_key') {
        credentials.addAll(_apiKeyFields(key ?? ''));
      } else {
        credentials['auth'] = auth.toJson();
      }
    }
    // Don't include `created_at`: the server assigns it server-side, and
    // Dart's `toIso8601String()` produces a local-time string the Go
    // server's strict time parser can't always handle. `format_urls`
    // goes through verbatim (the model's toJson handles omitempty for
    // empty maps; create always sends the full map when set).
    final response = await _client.post(
      Constants.apiDownstreams,
      body: {
        'id': downstream.id,
        'name': downstream.name,
        'base_url': downstream.baseUrl,
        ...credentials,
        'api_formats': downstream.apiFormats,
        'output_model_ids': downstream.outputModelIds,
        'format_urls': downstream.formatUrls,
      },
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  /// Editor update. Without [baseline], collection fields are omitted. With a
  /// baseline, only collection deltas are reconciled against a fresh GET.
  /// Model credentials are never read-back write intent.
  /// Omit [apiKeyChange] to preserve the entire stored auth object (including
  /// unknown OAuth fields); an explicit empty string clears the static key.
  Future<Downstream> update(
    Downstream downstream, {
    String? apiKeyChange,
    Downstream? baseline,
    void Function()? validateSession,
  }) async {
    if (baseline != null && baseline.id != downstream.id) {
      throw ArgumentError('Editor baseline must identify the same downstream.');
    }
    final credentials = apiKeyChange == null
        ? <String, dynamic>{}
        : _apiKeyFields(
            apiKeyChange,
            // The editor draft may predate this save, and the daemon wants the
            // whole auth block back; the baseline is the auth the editor loaded.
            preserveFrom: downstream.auth ?? baseline?.auth,
          );
    final body = <String, dynamic>{
      'name': downstream.name,
      'base_url': downstream.baseUrl,
      ...credentials,
    };
    // Only explicit editor deltas may replace collections. Reconcile against
    // fresh state so other admins' additions survive. This is not atomic CAS:
    // the daemon has no revision precondition for the final PUT.
    if (baseline != null) {
      bool changed(List<String> before, List<String> after) =>
          before.toSet().difference(after.toSet()).isNotEmpty ||
          after.toSet().difference(before.toSet()).isNotEmpty;
      final formatsChanged = changed(
        baseline.apiFormats,
        downstream.apiFormats,
      );
      final modelsChanged = changed(
        baseline.outputModelIds,
        downstream.outputModelIds,
      );
      final urlKeys = {
        ...baseline.formatUrls.keys,
        ...downstream.formatUrls.keys,
      };
      final editedUrls = urlKeys
          .where(
            (key) => baseline.formatUrls[key] != downstream.formatUrls[key],
          )
          .toList();
      if (formatsChanged || modelsChanged || editedUrls.isNotEmpty) {
        validateSession?.call();
        final current = await get(downstream.id);
        validateSession?.call();
        List<String> reconcile(
          List<String> before,
          List<String> draft,
          List<String> latest,
        ) => [
          ...{
            ...latest.where((id) => !before.contains(id) || draft.contains(id)),
            ...draft.where((id) => !before.contains(id)),
          },
        ];
        if (formatsChanged) {
          body['api_formats'] = reconcile(
            baseline.apiFormats,
            downstream.apiFormats,
            current.apiFormats,
          );
        }
        if (modelsChanged) {
          body['output_model_ids'] = reconcile(
            baseline.outputModelIds,
            downstream.outputModelIds,
            current.outputModelIds,
          );
        }
        if (editedUrls.isNotEmpty) {
          final urls = Map<String, String>.of(current.formatUrls);
          for (final key in editedUrls) {
            final value = downstream.formatUrls[key];
            if (value == null) {
              urls.remove(key);
            } else {
              urls[key] = value;
            }
          }
          body['format_urls'] = urls;
        }
      }
    }
    validateSession?.call();
    final response = await _client.put(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(downstream.id)}',
      body: body,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  /// Intentional API-key replacement only. An empty key explicitly clears it;
  /// masks are not new credentials. Omission/preservation uses unrelated patches
  /// instead.
  ///
  /// [preserveFrom] is the row's current auth block as the caller last saw it.
  /// The daemon replaces a non-nil `auth` wholesale, so without it a bare
  /// `{type, api_key}` would drop the row's declared `extra_headers`. Every
  /// editor path has this block already, so no extra read is needed.
  Future<Downstream> saveApiKey(
    String id,
    String key, {
    DownstreamAuth? preserveFrom,
  }) => patchFields(id, _apiKeyFields(key, preserveFrom: preserveFrom));

  /// Replace the custom request headers on a downstream.
  ///
  /// The daemon surfaces `extra_headers` for both auth types but exposes no
  /// header-only endpoint, so this reads the current auth block, edits it, and
  /// writes it back. The echoed credential is whatever the daemon just returned:
  /// for an api_key row that is the `***` mask, and for an OAuth row the
  /// `client_secret` is the same mask. PUT preserves both on sight, which is what
  /// keeps this from being a credential write. A row with no stored credential
  /// has nothing to preserve, so it needs no guard. [headers] of `null` clears
  /// the block.
  ///
  /// Sending the whole auth block is what the daemon requires — a non-nil `auth`
  /// replaces it wholesale — so any field the GET did not return cannot survive.
  /// The daemon has no revision precondition, so this is last-write-wins: a
  /// concurrent auth edit between the read and the write is overwritten, and the
  /// PUT's own echo cannot reveal that it happened.
  Future<Downstream> saveHeaders(
    String id,
    Map<String, Object?>? headers,
  ) async {
    final problem = validateExtraHeaders(headers);
    if (problem != null) throw ArgumentError(problem);
    final current = await get(id);
    final auth = current.auth;
    if (auth == null) {
      throw ArgumentError(
        'This provider has no authentication settings to edit.',
      );
    }
    final block = auth.toJson();
    if (headers == null || headers.isEmpty) {
      block.remove('extra_headers');
    } else {
      block['extra_headers'] = headers;
    }
    return patchFields(id, {'auth': block});
  }

  /// Preserve sends no credential write; change/clear are explicit replacements.
  /// [preserveFrom] carries the row's current auth block so its declared headers
  /// survive a key write.
  Future<Downstream> saveApiKeyIntent(
    String id,
    SecretIntent intent, {
    DownstreamAuth? preserveFrom,
  }) => switch (intent) {
    PreserveSecret() => get(id),
    ChangeSecret(:final value) => saveApiKey(
      id,
      value,
      preserveFrom: preserveFrom,
    ),
    ClearSecret() => saveApiKey(id, '', preserveFrom: preserveFrom),
  };

  /// Replace a complete OAuth draft without accidentally dropping its secret.
  /// The draft's secret is not write intent: preserve uses fresh server state
  /// (including its mask, which PUT preserves), change rejects masks, and clear
  /// sends an explicit empty value. Unknown draft recipe fields survive.
  Future<Downstream> saveOAuthRecipe(
    String id,
    DownstreamAuth recipe, {
    required SecretIntent clientSecret,
    void Function()? validateSession,
  }) async {
    if (!recipe.isOAuth) {
      throw ArgumentError('OAuth recipes require nested OAuth authentication.');
    }
    final auth = recipe.toJson()..remove('client_secret');
    // Older client drafts used arrays; Tresor's wire contract is a
    // space-separated string. Normalize without mutating the caller's draft.
    final scopes = auth['scopes'];
    if (scopes is List) {
      if (scopes.any((scope) => scope is! String)) {
        throw ArgumentError('OAuth scopes must contain only strings.');
      }
      auth['scopes'] = scopes.cast<String>().join(' ');
    } else if (scopes != null && scopes is! String) {
      throw ArgumentError('OAuth scopes must be a space-separated string.');
    }
    switch (clientSecret) {
      case PreserveSecret():
        final current = await get(id);
        final stored = current.auth?.toJson();
        if (current.auth?.isOAuth != true ||
            stored == null ||
            stored['client_secret'] is! String) {
          throw StateError(
            'No OAuth client secret is available to preserve. Explicitly '
            'choose change or clear (for a public client).',
          );
        }
        auth['client_secret'] = stored['client_secret'];
      case ChangeSecret(:final value):
        if (value.isEmpty || value == Constants.maskedApiKey) {
          throw ArgumentError(
            'Use clear for an empty secret; masks are not new secrets.',
          );
        }
        auth['client_secret'] = value;
      case ClearSecret():
        auth['client_secret'] = '';
    }
    validateSession?.call();
    return patchFields(id, {'auth': auth});
  }

  /// Patch an arbitrary subset of fields on a saved downstream. The
  /// Tresor backend supports `*string` / `*[]string` pointer fields on
  /// PUT, so any field we omit is preserved on the server side. Used by
  /// the detail pane to commit small inline edits (toggle a format,
  /// change the URL, save a new API key) without round-tripping the full
  /// row.
  Future<Downstream> patchFields(String id, Map<String, dynamic> patch) async {
    final response = await _client.put(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}',
      body: patch,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  /// Intentional path replacement; an empty map explicitly clears overrides.
  /// Paths replace the request path, not the provider's base URL.
  Future<Downstream> saveFormatPaths(String id, Map<String, String> paths) {
    for (final entry in paths.entries) {
      final path = entry.value;
      final error = validateFormatPath(path);
      if (error != null) {
        throw ArgumentError.value(path, entry.key, error);
      }
    }
    return patchFields(id, {'format_paths': Map<String, String>.of(paths)});
  }

  /// Dedicated availability toggle. Never serialize the resource here: auth,
  /// model IDs and routing configuration must remain untouched.
  Future<Downstream> setEnabled(String id, bool enabled) =>
      patchFields(id, {'is_enabled': enabled});

  /// Fetch the unmasked API key for a saved downstream. Calls the admin
  /// `GET /api/downstreams/{id}?reveal=1` endpoint, which the Tresor
  /// daemon treats as opt-in (the key is otherwise masked as `"***"`).
  /// Returns `null` when the downstream has no key saved.
  Future<String?> revealApiKey(String id) async {
    final response = await _client.get(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}?reveal=1',
    );
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      // Only static nested auth has an API key to reveal.
      final key = Downstream.fromJson(json).apiKey;
      if (key is String && key.isNotEmpty && key != Constants.maskedApiKey) {
        return key;
      }
      return null;
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  /// Add a single model ID to a saved downstream without re-rendering the
  /// full form. Mirrors the `POST /api/downstreams/{id}/models` endpoint
  /// in the Tresor Go backend.
  Future<Downstream> addModelId(String id, String modelId) async {
    final response = await _client.post(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}/models',
      body: {'model_id': modelId},
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  Future<void> delete(String id) async {
    final response = await _client.delete(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}',
    );
    if (response.statusCode != 200 && response.statusCode != 204) {
      throw ApiClient.parseError(response, prefix: 'Downstream');
    }
  }

  /// Fetch model IDs from the downstream provider for a saved downstream.
  /// The server probes the provider's /models endpoints and returns the
  /// discovered IDs as `{"model_ids": [...]}`. The IDs are NOT
  /// auto-persisted — callers decide which to add via the per-row
  /// `addModelId` (POST /api/downstreams/{id}/models) endpoint.
  Future<List<String>> fetchModels(String id) async {
    final response = await _client.post(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}/fetch-models',
      timeout: modelDiscoveryTimeout,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final ids = _decodeDiscoveredModels(response.body);
      return _validateDiscoveredModelIds(ids);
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
  ///
  /// This endpoint still uses top-level `api_key` in v0.11.0. Do not reuse
  /// downstream CRUD auth serialization here: unsaved discovery is API-key
  /// only, while saved OAuth providers use [fetchModels] after login.
  Future<List<String>> fetchModelsForNew({
    required String baseUrl,
    required String apiKey,
    List<String> formats = const [],
  }) async {
    final response = await _client.post(
      Constants.apiFetchModels,
      timeout: modelDiscoveryTimeout,
      body: {
        'base_url': baseUrl,
        'api_key': apiKey,
        if (formats.isNotEmpty) 'formats': List<String>.of(formats),
      },
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final ids = _decodeDiscoveredModels(response.body);
      return _validateDiscoveredModelIds(ids);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }

  List<String> _validateDiscoveredModelIds(List<dynamic> ids) {
    if (ids.any((id) => id is! String)) {
      throw const FormatException(
        'Invalid model discovery response: model_ids must contain strings.',
      );
    }
    return List<String>.from(ids, growable: false);
  }

  /// An absent/malformed catalog is a protocol failure, not zero models.
  List<dynamic> _decodeDiscoveredModels(String body) {
    final json = jsonDecode(body);
    if (json is! Map<String, dynamic> || json['model_ids'] is! List) {
      throw const FormatException(
        'Invalid model discovery response: expected a model_ids list.',
      );
    }
    return json['model_ids'] as List<dynamic>;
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
      '${Constants.apiDownstreams}/${Uri.encodeComponent(id)}/models/$encoded',
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return Downstream.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Downstream');
  }
}
