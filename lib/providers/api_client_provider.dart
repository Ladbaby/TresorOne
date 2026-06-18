import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/constants.dart';
import '../core/http_client.dart';
import 'connection_provider.dart';

part 'api_client_provider.g.dart';

@Riverpod(keepAlive: true)
ApiClient apiClient(ApiClientRef ref) {
  final connection = ref.watch(connectionNotifierProvider);
  final client = ApiClient(
    client: http.Client(),
    baseUrl: connection.config.baseUrl,
    token: connection.token,
    timeout: Constants.apiTimeout,
  );

  // Close the underlying HTTP client when this provider is rebuilt or
  // disposed, preventing socket leaks when connection state changes.
  ref.onDispose(() => client.dispose());

  // Wire 401 handler: disconnect — Tresor v0.4.4+ uses cookie-based
  // session auth with no token refresh. A 401 means the session is
  // invalid or the password changed, so re-auth is required.
  client.onAuthError = () async {
    final notifier = ref.read(connectionNotifierProvider.notifier);
    await notifier.disconnect();
  };

  return client;
}
