import 'package:json_annotation/json_annotation.dart';

part 'plugin.g.dart';

/// Represents a plugin available in Tresor.
/// Matches the server's PluginInfo struct.
@JsonSerializable()
class Plugin {
  final String id;
  final String description;
  @JsonKey(name: 'config_schema')
  final dynamic configSchema;

  const Plugin({
    required this.id,
    required this.description,
    this.configSchema,
  });

  factory Plugin.fromJson(Map<String, dynamic> json) =>
      _$PluginFromJson(json);

  Map<String, dynamic> toJson() => _$PluginToJson(this);
}
