import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/quota.dart';

/// Provider allowance readings, wrapping the daemon's quota endpoints.
///
/// The feature is deliberately quiet: a provider that declares no quota, or
/// whose declaration cannot be read, is simply absent from the response.
/// There is no "unsupported" flag and no error field — a provider nobody has
/// described looks exactly like one that does not report an allowance, and
/// the UI renders nothing for it.
class QuotaService {
  final ApiClient _client;

  QuotaService(this._client);

  /// Every current reading in one call, from the daemon's cache.
  ///
  /// One request covers all providers because the UI shows them all at once;
  /// a stale reading is served as-is and refreshed daemon-side, so this never
  /// waits on a vendor.
  Future<Map<String, QuotaReading>> list() async {
    final response = await _client.get(Constants.apiQuotas);
    return _decodeEnvelope(response);
  }

  /// Re-read every enabled provider that declares a quota, then serve the
  /// readings. This is what opening the provider list asks for: a cached
  /// figure is either missing or describes a key the user has since replaced.
  ///
  /// Talks to vendors through the daemon, so it gets a generous timeout.
  Future<Map<String, QuotaReading>> refreshAll() async {
    final response = await _client.post(
      Constants.apiQuotas,
      timeout: Constants.quotaReadTimeout,
    );
    return _decodeEnvelope(response);
  }

  /// Read one provider's allowance now. Errors when the vendor cannot be
  /// read; the caller decides whether that is worth showing (usually not).
  Future<QuotaReading> refresh(String downstreamId) async {
    final response = await _client.post(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(downstreamId)}/quota/refresh',
      timeout: Constants.quotaReadTimeout,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return QuotaReading.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw ApiClient.parseError(response, prefix: 'Quota');
  }

  /// Ask a provider's endpoint what it reports and let the daemon fill in the
  /// balance declaration from the answer.
  ///
  /// The endpoint rides on the request: an endpoint alone is not a valid
  /// declaration, so it cannot be saved before discovery found a balance to
  /// go with it. One clear figure is adopted (saved and read) immediately;
  /// several plausible figures come back as a ranked list of candidates.
  Future<QuotaDiscoverResult> discover(
    String downstreamId,
    String endpoint,
  ) async {
    final response = await _client.post(
      '${Constants.apiDownstreams}/${Uri.encodeComponent(downstreamId)}/quota/discover',
      body: {'endpoint': endpoint},
      timeout: Constants.quotaReadTimeout,
    );
    if (response.statusCode >= 200 && response.statusCode < 300) {
      return QuotaDiscoverResult.fromJson(
        jsonDecode(response.body) as Map<String, dynamic>,
      );
    }
    throw ApiClient.parseError(response, prefix: 'Quota');
  }

  Map<String, QuotaReading> _decodeEnvelope(http.Response response) {
    if (response.statusCode >= 200 && response.statusCode < 300) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return QuotaReading.mapFromJson(json['quotas']);
    }
    throw ApiClient.parseError(response, prefix: 'Quota');
  }
}
