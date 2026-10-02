import 'dart:convert';

import '../core/constants.dart';
import '../core/http_client.dart';
import '../models/daemon_version.dart';

/// Best-effort optional capability probe; failure must not break core login.
class DaemonVersionService {
  final ApiClient _client;

  DaemonVersionService(this._client);

  Future<DaemonVersion> fetch() async {
    try {
      final response = await _client.get(Constants.apiVersion);
      if (response.statusCode != 200) return const DaemonVersion();
      final json = jsonDecode(response.body);
      if (json is! Map<String, dynamic>) return const DaemonVersion();
      return DaemonVersion.fromJson(json);
    } catch (_) {
      // Missing endpoints, malformed responses and network errors all leave
      // capabilities unknown. Never fall back to a guessed credential schema.
      return const DaemonVersion();
    }
  }
}
