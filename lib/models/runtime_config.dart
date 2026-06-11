import 'package:json_annotation/json_annotation.dart';

part 'runtime_config.g.dart';

/// Runtime configuration of the Tresor daemon.
@JsonSerializable()
class RuntimeConfig {
  final String bindAddr;
  final String? adminPassword;
  final String dbPath;
  final String proxyMode;
  final String logLevel;

  const RuntimeConfig({
    required this.bindAddr,
    this.adminPassword,
    required this.dbPath,
    required this.proxyMode,
    required this.logLevel,
  });

  factory RuntimeConfig.fromJson(Map<String, dynamic> json) =>
      _$RuntimeConfigFromJson(json);

  Map<String, dynamic> toJson() => _$RuntimeConfigToJson(this);

  RuntimeConfig copyWith({
    String? bindAddr,
    String? adminPassword,
    String? dbPath,
    String? proxyMode,
    String? logLevel,
  }) {
    return RuntimeConfig(
      bindAddr: bindAddr ?? this.bindAddr,
      adminPassword: adminPassword ?? this.adminPassword,
      dbPath: dbPath ?? this.dbPath,
      proxyMode: proxyMode ?? this.proxyMode,
      logLevel: logLevel ?? this.logLevel,
    );
  }
}
