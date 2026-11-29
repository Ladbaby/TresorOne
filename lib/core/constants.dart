/// App-wide constants
class Constants {
  const Constants._();

  /// Default Tresor admin port
  static const int defaultPort = 11510;

  /// Width below which the app switches to its mobile layout.
  ///
  /// The dashboard already keys its three layouts off this: at or above it the
  /// desktop/tablet chrome (including the custom window title bar) is shown,
  /// below it the header is dropped for a plain Material bar. Anything else that
  /// sheds detail on a narrow window must use the same threshold, or the graph
  /// and the window chrome disagree about which mode the app is in.
  static const double mobileBreakpoint = 600.0;

  /// API base paths
  static const String apiAuth = '/api/auth';
  static const String apiDownstreams = '/api/downstreams';
  static const String apiAliases = '/api/aliases';
  static const String apiRules = '/api/rules';
  static const String apiPlugins = '/api/plugins';
  static const String apiPluginPackages = '/api/plugin-packages';

  /// Provider profiles (v0.13+). A daemon without them answers 404/503, which
  /// the client treats as "feature absent" rather than an error.
  static const String apiProviderCatalog = '/api/provider-catalog';
  static const String apiProviderCatalogRefresh =
      '/api/provider-catalog/refresh';
  static const String apiProviders = '/api/providers';
  static const String apiProviderInstall = '/api/providers/install';
  static const String apiPluginPackageInstall = '/api/plugin-packages/install';
  static const String apiPluginPackageRemote =
      '/api/plugin-packages/install-remote';
  static const String apiPluginPackageEnabled = '/api/plugin-packages/enabled';
  static const String apiConfig = '/api/config';
  static const String apiLogLevel = '/api/log_level';
  static const String apiLogs = '/api/logs';
  static const String apiLogStream = '/api/logs/stream';
  static const String apiHealth = '/api/health';
  static const String apiVersion = '/api/version';
  static const String apiStats = '/api/stats';

  /// Provider allowance readings. GET serves what is cached; POST re-reads
  /// every enabled provider first (what opening the provider list asks for).
  static const String apiQuotas = '/api/quotas';

  /// Public icon fetch endpoint. No auth required: the daemon looks up
  /// the model name, returns an SVG, and falls back to a generic glyph
  /// when nothing matches. See `internal/api/icons.go` in Tresor.
  static const String apiIcons = '/api/icons';

  /// Admin-only icon index refresh. Forces the daemon to re-pull the
  /// CDN's slug catalog and reseed its in-memory index.
  static const String apiIconsRefresh = '/api/icons/refresh';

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

  /// How often the Dashboard stats auto-refresh.
  static const Duration statsAutoRefreshInterval = Duration(seconds: 60);

  /// Keep-fresh nudge for allowance readings while the provider list is on
  /// screen. The daemon does the poll-side work; this only re-serves its cache.
  static const Duration quotaRefreshInterval = Duration(minutes: 5);

  /// A quota read talks to the vendor through the daemon, so it gets the same
  /// generous budget as model discovery rather than the default API timeout.
  static const Duration quotaReadTimeout = Duration(seconds: 60);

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

/// API format id → display-label pairs used anywhere the app renders
/// format chips (downstream detail pane, legacy create/edit form).
///
/// The wire `id` values (`openai`, `openai_responses`, `anthropic`,
/// `gemini`) must match the server's `DownstreamFormat` enum strings.
/// Adding a new format on the server means adding a new entry here so
/// the chip/pill widgets can render its label and icon.
const List<ApiFormatOption> apiFormatOptions = <ApiFormatOption>[
  ApiFormatOption('openai', 'OpenAI'),
  ApiFormatOption('openai_responses', 'OpenAI Responses'),
  ApiFormatOption('anthropic', 'Anthropic'),
  ApiFormatOption('gemini', 'Google Gemini'),
];

/// A single API format entry: a wire `id` (snake_case, matches the
/// server enum) plus a human-readable `label` used by chips, pills,
/// and per-format URL rows.
class ApiFormatOption {
  final String id;
  final String label;
  const ApiFormatOption(this.id, this.label);
}
