import 'package:json_annotation/json_annotation.dart';

part 'connection_config.g.dart';

/// Configuration for connecting to a Tresor daemon.
///
/// Two usage modes:
/// - **Remote**: Provide [endpoint] (e.g. "http://10.0.0.1:8080") — host, port,
///   and useTls are derived from it.
/// - **Local**: Provide [host] and [port] directly (isLocalMode = true).
@JsonSerializable()
class ConnectionConfig {
  final String host;
  final int port;
  final bool useTls;
  final String? adminPassword;
  final bool isLocalMode;

  /// Full endpoint URL (e.g. "https://my-server:11510").
  /// When present, [host], [port], and [useTls] are derived from it.
  @JsonKey(name: 'endpoint', includeIfNull: true)
  final String? endpoint;

  const ConnectionConfig({
    required this.host,
    required this.port,
    this.useTls = false,
    this.adminPassword,
    this.isLocalMode = false,
    this.endpoint,
  });

  /// Convenience constructor for remote connections via endpoint URL.
  factory ConnectionConfig.remote({
    required String endpoint,
    String? adminPassword,
  }) {
    final uri = Uri.parse(endpoint);
    return ConnectionConfig(
      host: uri.host,
      port: uri.port,
      useTls: uri.scheme == 'https',
      adminPassword: adminPassword,
      isLocalMode: false,
      endpoint: endpoint,
    );
  }

  factory ConnectionConfig.fromJson(Map<String, dynamic> json) =>
      _$ConnectionConfigFromJson(json);

  Map<String, dynamic> toJson() => _$ConnectionConfigToJson(this);

  /// The full base URL for the API client.
  /// Uses [endpoint] directly when available; otherwise composes from parts.
  String get baseUrl =>
      endpoint ?? '${useTls ? 'https' : 'http'}://$host:$port';

  ConnectionConfig copyWith({
    String? host,
    int? port,
    bool? useTls,
    String? adminPassword,
    bool? isLocalMode,
    String? endpoint,
  }) {
    return ConnectionConfig(
      host: host ?? this.host,
      port: port ?? this.port,
      useTls: useTls ?? this.useTls,
      adminPassword: adminPassword ?? this.adminPassword,
      isLocalMode: isLocalMode ?? this.isLocalMode,
      endpoint: endpoint ?? this.endpoint,
    );
  }
}
