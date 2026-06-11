import 'package:json_annotation/json_annotation.dart';

part 'connection_config.g.dart';

/// Configuration for connecting to a Tresor daemon.
@JsonSerializable()
class ConnectionConfig {
  final String host;
  final int port;
  final bool useTls;
  final String? adminPassword;
  final bool isLocalMode;

  const ConnectionConfig({
    required this.host,
    required this.port,
    this.useTls = false,
    this.adminPassword,
    this.isLocalMode = false,
  });

  factory ConnectionConfig.fromJson(Map<String, dynamic> json) =>
      _$ConnectionConfigFromJson(json);

  Map<String, dynamic> toJson() => _$ConnectionConfigToJson(this);

  /// The full base URL for the API client
  String get baseUrl => '${useTls ? 'https' : 'http'}://$host:$port';

  ConnectionConfig copyWith({
    String? host,
    int? port,
    bool? useTls,
    String? adminPassword,
    bool? isLocalMode,
  }) {
    return ConnectionConfig(
      host: host ?? this.host,
      port: port ?? this.port,
      useTls: useTls ?? this.useTls,
      adminPassword: adminPassword ?? this.adminPassword,
      isLocalMode: isLocalMode ?? this.isLocalMode,
    );
  }
}
