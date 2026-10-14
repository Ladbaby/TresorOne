/// Optional daemon-reported metadata, used for display only.
class DaemonVersion {
  final String? version;
  final String? buildTime;

  const DaemonVersion({this.version, this.buildTime});

  factory DaemonVersion.fromJson(Map<String, dynamic> json) => DaemonVersion(
    version: json['version'] is String ? json['version'] as String : null,
    buildTime: json['build_time'] is String
        ? json['build_time'] as String
        : null,
  );
}
