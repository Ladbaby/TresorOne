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

  /// Audited stable families and explicitly audited prereleases are eligible.
  /// Do not generalize a prerelease audit to other RC/dev or future versions.
  DownstreamAuthContract get downstreamAuthContract {
    if (_isAuditedRc3) return DownstreamAuthContract.nestedAuth;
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

  // Audited tag: 70ed844c835fd4f83678784ed0bfedb7097e1d25.
  bool get _isAuditedRc3 =>
      version == 'v0.12.0-rc.3' || version == '0.12.0-rc.3';

  bool get supportsV011Features =>
      downstreamAuthContract == DownstreamAuthContract.nestedAuth;
}
