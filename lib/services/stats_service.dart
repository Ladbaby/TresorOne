import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/usage_stats.dart';

/// Fetches aggregated token-usage statistics from the Tresor daemon's
/// `GET /api/stats` endpoint.
class StatsService {
  final ApiClient _client;

  StatsService(this._client);

  /// Fetch stats for a named [range] preset, or a custom date range when
  /// [range] is `'custom'` (requires [from] and [to]).
  ///
  /// Presets: `today`, `yesterday`, `last_7_days` (default), `last_14_days`,
  /// `last_4_weeks`, `this_month`, `last_month`, `this_year`, `last_year`,
  /// `custom`.
  ///
  /// [bucket] picks the series granularity (`hour`, `day`, `week`, `month`).
  /// Only the client knows how wide the chart is, so it asks for the
  /// granularity that keeps the bars readable rather than accepting whatever
  /// the preset happens to default to. Omit it and the daemon keeps its own
  /// per-preset default.
  Future<UsageStats> fetch({
    String range = 'last_7_days',
    DateTime? from,
    DateTime? to,
    String? bucket,
  }) async {
    final query = <String, String>{'range': range};
    if (range == 'custom' && from != null && to != null) {
      query['from'] = from.toIso8601String().substring(0, 10);
      query['to'] = to.toIso8601String().substring(0, 10);
    }
    if (bucket != null) query['bucket'] = bucket;
    final response = await _client.get(
      Constants.apiStats,
      queryParameters: query,
    );
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return UsageStats.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Stats');
  }
}
