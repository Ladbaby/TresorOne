/// App-wide constants
class Constants {
  const Constants._();

  /// Default Tresor admin port
  static const int defaultPort = 11510;

  /// API base paths
  static const String apiAuth = '/api/auth';
  static const String apiDownstreams = '/api/downstreams';
  static const String apiAliases = '/api/aliases';
  static const String apiRules = '/api/rules';
  static const String apiPlugins = '/api/plugins';
  static const String apiConfig = '/api/config';
  static const String apiLogLevel = '/api/log_level';
  static const String apiLogs = '/api/logs';
  static const String apiLogStream = '/api/logs/stream';
  static const String apiHealth = '/api/health';
  static const String apiVersion = '/api/version';

  /// SSE reconnect backoff
  static const Duration sseMinBackoff = Duration(seconds: 1);
  static const Duration sseMaxBackoff = Duration(seconds: 30);

  /// Log viewer ring buffer size
  static const int logBufferSize = 1000;

  /// Health check interval when idle
  static const Duration healthCheckInterval = Duration(seconds: 30);

  /// Default API timeout
  static const Duration apiTimeout = Duration(seconds: 10);

  /// Tresor GitHub releases
  static const String githubReleases =
      'https://github.com/Ladbaby/Tresor/releases';
}
