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

  /// Fetch model IDs from a provider using raw credentials.
  /// Used by the new-downstream form before the downstream is saved.
  static const String apiFetchModels = '/api/fetch-models';

  /// Sentinel value the Tresor server uses to mask an existing API key
  /// on GET. The client must not echo this string back to the server
  /// on update or the real key will be overwritten with "***".
  static const String maskedApiKey = '***';

  /// SSE reconnect backoff
  static const Duration sseMinBackoff = Duration(seconds: 15);
  static const Duration sseMaxBackoff = Duration(seconds: 30);

  /// Log viewer ring buffer size
  static const int logBufferSize = 1000;

  /// Health check interval when idle
  static const Duration healthCheckInterval = Duration(seconds: 60);

  /// Startup connection verification timeout
  static const Duration startupVerifyTimeout = Duration(seconds: 3);

  /// Default API timeout
  static const Duration apiTimeout = Duration(seconds: 10);

  /// Tresor GitHub releases API (for fetching release metadata via REST API)
  static const String githubReleasesApi =
      'https://api.github.com/repos/Ladbaby/Tresor/releases';

  /// Tresor GitHub releases web URL (for display in UI, e.g. About screen)
  static const String githubReleases =
      'https://github.com/Ladbaby/Tresor/releases';

  /// Tresor example config URL (downloaded for local mode setup)
  static const String tresorConfigExample =
      'https://raw.githubusercontent.com/Ladbaby/Tresor/main/config.example.yaml';
}
