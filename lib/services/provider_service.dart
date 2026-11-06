import 'dart:convert';

import 'package:http/http.dart' as http;

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/provider_profile.dart';

/// Raised when the provider feature is unavailable or the daemon rejects a call.
///
/// [unsupported] distinguishes "this daemon has no provider profiles" (404/503,
/// hide the feature) from a real failure that deserves an error banner.
class ProviderException implements Exception {
  final String message;
  final int? statusCode;

  const ProviderException(this.message, {this.statusCode});

  /// The daemon does not serve the provider API at all.
  bool get unsupported => statusCode == 404 || statusCode == 503;

  @override
  String toString() => message;
}

/// Provider profiles: an online catalog of installable downstream recipes.
///
/// Every method surfaces the daemon's own message, because the daemon writes
/// provider-profile errors as user-facing sentences (including the catalog
/// refresh cooldown). The one exception is a 404/503, which means the feature is
/// absent rather than broken.
class ProviderService {
  final ApiClient _client;

  /// A catalog refresh downloads the remote index, so it is slower than a CRUD
  /// call; install/update may additionally download plugin packages.
  final Duration installTimeout;

  ProviderService(
    this._client, {
    this.installTimeout = const Duration(seconds: 60),
  });

  /// `GET /api/provider-catalog`.
  ///
  /// Note that an empty entry list is normal: the catalog has no compiled-in
  /// fallback, so [ProviderCatalog.error] carries the reason.
  Future<ProviderCatalog> catalog() async {
    final response = await _client.get(Constants.apiProviderCatalog);
    _throwIfUnsupported(response, 'Provider catalog');
    if (response.statusCode != 200) _failure(response, 'Provider catalog');
    return _decode(
      response,
      (json) => ProviderCatalog.fromJson(json),
      'Provider catalog',
    );
  }

  /// `POST /api/provider-catalog/refresh`.
  ///
  /// The daemon enforces a one-hour cooldown after a failed fetch and answers
  /// 502 with a sentence saying so. That message is surfaced verbatim and must
  /// not be retried in a loop.
  Future<ProviderCatalog> refreshCatalog() async {
    final response = await _client.post(
      Constants.apiProviderCatalogRefresh,
      timeout: installTimeout,
    );
    _throwIfUnsupported(response, 'Provider catalog');
    if (response.statusCode != 200) _failure(response, 'Provider catalog');
    // The refresh call returns only a status, so re-read the catalog for the
    // authoritative entry list.
    return catalog();
  }

  /// `GET /api/providers` — installed downstreams with provenance.
  Future<List<InstalledProvider>> installed() async {
    final response = await _client.get(Constants.apiProviders);
    _throwIfUnsupported(response, 'Provider profiles');
    if (response.statusCode != 200) _failure(response, 'Provider profiles');
    return _decodeList(
      response,
      InstalledProvider.fromJson,
      'Provider profiles',
    );
  }

  /// `POST /api/providers/install`.
  ///
  /// Installing the same catalog entry twice is normal (two accounts); the
  /// daemon disambiguates the id and name. [allowPlugins] is the user's consent
  /// for executable code — without it the profile still installs and reports the
  /// skipped plugin bindings in [ProviderInstallResult.conflicts].
  ///
  /// [region] selects which of the profile's endpoint choices to install at.
  /// Empty takes the profile's default; an id is validated against the recipe
  /// by the daemon, so an unknown one fails the install instead of quietly
  /// landing at another endpoint.
  Future<ProviderInstallResult> install({
    String? profileId,
    Map<String, dynamic>? profile,
    String? downstreamId,
    String? apiKey,
    String? clientSecret,
    bool allowPlugins = false,
    String? region,
  }) async {
    if (profileId == null && profile == null) {
      throw ArgumentError(
        'An install needs a profile_id or an inline profile.',
      );
    }
    final response = await _client.post(
      Constants.apiProviderInstall,
      body: {
        'profile_id': ?profileId,
        'profile': ?profile,
        if (downstreamId != null && downstreamId.isNotEmpty)
          'downstream_id': downstreamId,
        'api_key': ?apiKey,
        'client_secret': ?clientSecret,
        'allow_plugins': allowPlugins,
        if (region != null && region.isNotEmpty) 'region': region,
      },
      timeout: installTimeout,
    );
    _throwIfUnsupported(response, 'Provider profiles');
    if (response.statusCode != 201 && response.statusCode != 200) {
      _failure(response, 'Install');
    }
    return _decode(
      response,
      (json) => ProviderInstallResult.fromJson(json),
      'Install result',
    );
  }

  void _throwIfUnsupported(http.Response response, String prefix) {
    if (response.statusCode == 404 || response.statusCode == 503) {
      throw ProviderException(
        '$prefix are not available on this daemon.',
        statusCode: response.statusCode,
      );
    }
  }

  T _decode<T>(
    http.Response response,
    T Function(Map<String, dynamic> json) build,
    String label,
  ) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is Map<String, dynamic>) return build(decoded);
      throw const FormatException('not a JSON object');
    } catch (_) {
      throw ProviderException('Invalid $label response');
    }
  }

  /// `GET /api/providers` answers with an array, not an object.
  List<T> _decodeList<T>(
    http.Response response,
    T Function(Map<String, dynamic> json) build,
    String label,
  ) {
    try {
      final decoded = jsonDecode(response.body);
      if (decoded is! List) throw const FormatException('not a JSON array');
      return [
        for (final item in decoded)
          if (item is Map<String, dynamic>) build(item),
      ];
    } catch (_) {
      throw ProviderException('Invalid $label response');
    }
  }

  /// The daemon writes provider-profile errors as user-facing sentences, so the
  /// bare message is surfaced rather than a prefixed wrapper.
  Never _failure(http.Response response, String label) {
    throw ProviderException(
      _message(response) ?? '$label failed (HTTP ${response.statusCode})',
      statusCode: response.statusCode,
    );
  }

  String? _message(http.Response response) {
    if (response.body.isEmpty) return null;
    try {
      final json = jsonDecode(response.body);
      if (json is Map && json['error'] is String) {
        final message = (json['error'] as String).trim();
        return message.isEmpty ? null : message;
      }
    } catch (_) {
      // A non-JSON body (a proxy error page) is not a user-facing sentence.
    }
    return null;
  }
}
