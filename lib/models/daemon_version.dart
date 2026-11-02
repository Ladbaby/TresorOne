/// Optional daemon-reported metadata, used for display only.
class DaemonVersion {
  final String? version;
  final String? buildTime;

  /// The built-in dialects this daemon build can execute. Display only: a
  /// missing name explains why a provider's requests fail, but is never a
  /// compatibility gate.
  final List<String> wireAdapters;

  const DaemonVersion({
    this.version,
    this.buildTime,
    this.wireAdapters = const [],
  });

  factory DaemonVersion.fromJson(Map<String, dynamic> json) => DaemonVersion(
    version: json['version'] is String ? json['version'] as String : null,
    buildTime: json['build_time'] is String
        ? json['build_time'] as String
        : null,
    wireAdapters:
        (json['wire_adapters'] as List<dynamic>?)
            ?.whereType<String>()
            .where((name) => name.isNotEmpty)
            .toList(growable: false) ??
        const [],
  );
}
