/// Installed or available package metadata returned by the plugin package API.
class PluginPackage {
  final String id;
  final String version;
  final String description;
  final bool active;
  final bool compatible;
  final bool executable;
  final String? diagnostic;

  /// Ids of the provider-installed downstreams that own this package, straight
  /// from the daemon. Non-empty means the package belongs to a provider: it is
  /// not a rule plugin, and its enable switch and delete button must stay off
  /// because removing the provider is the only supported way to remove it.
  final List<String> managedBy;

  const PluginPackage({
    required this.id,
    required this.version,
    required this.description,
    required this.active,
    required this.compatible,
    required this.executable,
    this.diagnostic,
    this.managedBy = const [],
  });

  /// True when a provider profile installed this package.
  bool get isManaged => managedBy.isNotEmpty;

  factory PluginPackage.fromJson(Map<String, dynamic> json) => PluginPackage(
    id: json['id'] as String,
    version: json['version'] as String,
    description: json['description'] as String,
    active: json['active'] as bool,
    compatible: json['compatible'] as bool,
    executable: json['executable'] as bool,
    diagnostic: json['diagnostic'] as String?,
    // Omitted entirely when no provider owns it, so absence is the norm.
    managedBy:
        (json['managed_by'] as List<dynamic>?)
            ?.whereType<String>()
            .where((id) => id.isNotEmpty)
            .toList(growable: false) ??
        const [],
  );

  Map<String, dynamic> toJson() => {
    'id': id,
    'version': version,
    'description': description,
    'active': active,
    'compatible': compatible,
    'executable': executable,
    if (diagnostic != null) 'diagnostic': diagnostic,
    if (managedBy.isNotEmpty) 'managed_by': managedBy,
  };
}
