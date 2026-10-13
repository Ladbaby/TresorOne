/// Installed or available package metadata returned by the plugin package API.
class PluginPackage {
  final String id;
  final String version;
  final String description;
  final bool active;
  final bool compatible;
  final bool executable;
  final String? diagnostic;

  const PluginPackage({
    required this.id,
    required this.version,
    required this.description,
    required this.active,
    required this.compatible,
    required this.executable,
    this.diagnostic,
  });

  factory PluginPackage.fromJson(Map<String, dynamic> json) => PluginPackage(
    id: json['id'] as String,
    version: json['version'] as String,
    description: json['description'] as String,
    active: json['active'] as bool,
    compatible: json['compatible'] as bool,
    executable: json['executable'] as bool,
    diagnostic: json['diagnostic'] as String?,
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'version': version,
    'description': description,
    'active': active,
    'compatible': compatible,
    'executable': executable,
    if (diagnostic != null) 'diagnostic': diagnostic,
  };
}
