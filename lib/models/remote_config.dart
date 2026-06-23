import 'package:json_annotation/json_annotation.dart';

part 'remote_config.g.dart';

/// A stored remote connection entry (endpoint + admin password).
///
/// Used to remember previously connected remote Tresor daemons so the user
/// can quickly reconnect without re-entering credentials.
@JsonSerializable()
class RemoteConfig {
  /// Full endpoint URL (e.g. "https://my-server:11510").
  final String endpoint;

  /// Admin password for this remote.
  @JsonKey(name: 'admin_password', includeIfNull: false)
  final String? adminPassword;

  /// Human-readable label (derived from endpoint host if not set).
  @JsonKey(includeIfNull: true)
  final String? label;

  /// Timestamp of last successful connection.
  @JsonKey(name: 'last_connected_at')
  final DateTime? lastConnectedAt;

  const RemoteConfig({
    required this.endpoint,
    this.adminPassword,
    this.label,
    this.lastConnectedAt,
  });

  factory RemoteConfig.fromJson(Map<String, dynamic> json) =>
      _$RemoteConfigFromJson(json);

  Map<String, dynamic> toJson() => _$RemoteConfigToJson(this);

  /// Serialize for local storage, excluding [adminPassword].
  /// The password is stored separately via secure storage.
  Map<String, dynamic> toJsonForStorage() {
    final json = toJson();
    json.remove('admin_password');
    return json;
  }

  /// Display name: use [label] if set, otherwise the endpoint host.
  String get displayName => label ?? Uri.parse(endpoint).host;

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is RemoteConfig &&
        other.endpoint == endpoint &&
        other.adminPassword == adminPassword;
  }

  @override
  int get hashCode => endpoint.hashCode ^ adminPassword.hashCode;

  RemoteConfig copyWith({
    String? endpoint,
    String? adminPassword,
    String? label,
    DateTime? lastConnectedAt,
  }) {
    return RemoteConfig(
      endpoint: endpoint ?? this.endpoint,
      adminPassword: adminPassword ?? this.adminPassword,
      label: label ?? this.label,
      lastConnectedAt: lastConnectedAt ?? this.lastConnectedAt,
    );
  }
}
