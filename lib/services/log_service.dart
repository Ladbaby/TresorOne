import 'dart:convert';

import 'package:http/http.dart' as http;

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
    throw _parseError(response);
  }

  /// Create an SSE client for live log streaming.
  SseClient createStream() {
    return SseClient(client: _client);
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
    return Exception('Log error: $message');
  }
}
