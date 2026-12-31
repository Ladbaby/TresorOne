import 'package:json_annotation/json_annotation.dart';

part 'runtime_config.g.dart';

/// Runtime configuration of the Tresor daemon.
/// Matches the server's RuntimeConfigResponse (GET /api/config) and
/// RuntimeConfig (PUT /api/config).
@JsonSerializable()
class RuntimeConfig {
  /// Configured listener, when reported. Null is not a request to clear it.
  @JsonKey(name: 'bind_addr')
  final String? bindAddr;
  @JsonKey(name: 'proxy_mode')
  final String proxyMode;
  @JsonKey(name: 'proxy_api_keys')
  final List<String> proxyApiKeys;
  @JsonKey(name: 'admin_password_set')
  final bool adminPasswordSet;
  @JsonKey(name: 'default_tab')
  final String? defaultTab;
  @JsonKey(name: 'log_level')
  final String? logLevel;
  @JsonKey(name: 'capture_payloads')
  final bool capturePayloads;
  @JsonKey(name: 'retry_on_empty')
  final bool retryOnEmpty;

  /// Whether the daemon's Dashboard token counts include the cache-hit part of
  /// the prompt. Defaults to `true` — the daemon's own default — so a config
  /// response from an older daemon (which omits the field) reads as inclusive,
  /// matching what its totals already do.
  @JsonKey(name: 'dashboard_include_cache_tokens')
  final bool dashboardIncludeCacheTokens;

  const RuntimeConfig({
    required this.proxyMode,
    this.bindAddr,
    this.proxyApiKeys = const [],
    this.adminPasswordSet = false,
    this.defaultTab,
    this.logLevel,
    this.capturePayloads = false,
    this.retryOnEmpty = false,
    this.dashboardIncludeCacheTokens = true,
  });

  factory RuntimeConfig.fromJson(Map<String, dynamic> json) =>
      _$RuntimeConfigFromJson(json);

  Map<String, dynamic> toJson() => _$RuntimeConfigToJson(this);

  RuntimeConfig copyWith({
    String? proxyMode,
    String? bindAddr,
    List<String>? proxyApiKeys,
    bool? adminPasswordSet,
    String? defaultTab,
    String? logLevel,
    bool? capturePayloads,
    bool? retryOnEmpty,
    bool? dashboardIncludeCacheTokens,
  }) {
    return RuntimeConfig(
      proxyMode: proxyMode ?? this.proxyMode,
      bindAddr: bindAddr ?? this.bindAddr,
      proxyApiKeys: proxyApiKeys ?? this.proxyApiKeys,
      adminPasswordSet: adminPasswordSet ?? this.adminPasswordSet,
      defaultTab: defaultTab ?? this.defaultTab,
      logLevel: logLevel ?? this.logLevel,
      capturePayloads: capturePayloads ?? this.capturePayloads,
      retryOnEmpty: retryOnEmpty ?? this.retryOnEmpty,
      dashboardIncludeCacheTokens:
          dashboardIncludeCacheTokens ?? this.dashboardIncludeCacheTokens,
    );
  }
}
