import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../core/sse_client.dart';
import '../models/log_entry.dart';
import '../models/log_inspect.dart';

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

  /// Fetch the captured raw request/response bodies for a single log
  /// entry. Throws [ApiClient.parseError] when the server returns 404
  /// (capture was off or the entry aged out of the in-memory cache).
  Future<LogInspect> getInspect(int id) async {
    final response = await _client.get('${Constants.apiLogs}/$id/inspect');
    if (response.statusCode == 200) {
      final json = jsonDecode(response.body) as Map<String, dynamic>;
      return LogInspect.fromJson(json);
    }
    throw ApiClient.parseError(response, prefix: 'Log');
  }

  /// Create an SSE client for live log streaming.
  SseClient createStream() {
    return SseClient(client: _client);
  }
}
