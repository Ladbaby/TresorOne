import 'package:cookie_jar/cookie_jar.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../core/constants.dart';
import '../core/http_client.dart';
import 'connection_provider.dart';

part 'api_client_provider.g.dart';

@Riverpod(keepAlive: true)
ApiClient apiClient(ApiClientRef ref) {
  // In-memory cookie jar. Lives for the app's lifetime so the session
  // cookie from /api/auth/login is replayed on subsequent requests. Cleared
  // explicitly in ConnectionNotifier.disconnect() to avoid leaking cookies
  // across endpoints.
  final cookieJar = CookieJar();
  final client = ApiClient(
    client: http.Client(),
    baseUrl: 'http://127.0.0.1:11510',
    timeout: Constants.apiTimeout,
    cookieJar: cookieJar,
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
