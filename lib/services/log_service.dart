import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../core/sse_client.dart';
import '../models/log_entry.dart';

/// Fetch logs and manage SSE stream.
class LogService {
  final ApiClient _client;

  LogService(this._client);

  /// Fetch recent log entries.
  Future<List<LogEntry>> getRecent({int limit = 100}) async {
    final response = await _client.get(
      Constants.apiLogs,
      queryParameters: {'limit': '$limit'},
    );
    if (response.statusCode == 200) {
      final list = jsonDecode(response.body) as List<dynamic>;
      return list
          .map((j) => LogEntry.fromJson(j as Map<String, dynamic>))
          .toList();
    }
    throw ApiClient.parseError(response, prefix: 'Log');
  }

  /// Create an SSE client for live log streaming.
  SseClient createStream() {
    return SseClient(client: _client);
  }
}
