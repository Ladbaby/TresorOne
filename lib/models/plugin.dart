import 'package:json_annotation/json_annotation.dart';

part 'plugin.g.dart';

/// Represents a plugin available in Tresor.
@JsonSerializable()
class Plugin {
  final String id;
  final String name;
  final String description;

  const Plugin({
    required this.id,
    required this.name,
    required this.description,
  });

  factory Plugin.fromJson(Map<String, dynamic> json) => _$PluginFromJson(json);

  Map<String, dynamic> toJson() => _$PluginToJson(this);
}
