/// Credential write contract verified for a released daemon version.
/// Unknown must not be interpreted as permission to send legacy credentials:
/// v0.11 ignores that field, potentially reporting a successful keyless save.
enum DownstreamAuthContract { unknown, legacyApiKey, nestedAuth }

/// Optional daemon-reported metadata, distinct from the installed sidecar.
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

  /// Only the audited stable release families are eligible for writes.
  /// RC/dev builds can predate the final schema even with a 0.11 label;
  /// unknown/future families need explicit verification, not guesswork.
  DownstreamAuthContract get downstreamAuthContract {
    final match = RegExp(
      r'^v?0\.(10|11)\.(0|[1-9][0-9]*)$',
    ).firstMatch(version ?? '');
    if (match == null) return DownstreamAuthContract.unknown;
    final minor = int.parse(match.group(1)!);
    final patch = int.parse(match.group(2)!);
    if (minor == 11) return DownstreamAuthContract.nestedAuth;
    if (patch >= 4) return DownstreamAuthContract.legacyApiKey;
    return DownstreamAuthContract.unknown;
  }

  bool get supportsV011Features =>
      downstreamAuthContract == DownstreamAuthContract.nestedAuth;
}
