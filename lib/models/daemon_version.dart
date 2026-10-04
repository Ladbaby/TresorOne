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

  /// User-facing policy matches the same conservative classifier as writes.
  /// A version family is compatibility evidence, not endpoint verification.
  String get compatibilityDescription => switch (downstreamAuthContract) {
    DownstreamAuthContract.legacyApiKey =>
      'Legacy compatibility: stable v0.10.4–v0.10.x uses the API-key contract. '
          'OAuth, provider availability and request-path controls require stable v0.11.x.',
    DownstreamAuthContract.nestedAuth =>
      'Stable v0.11.x compatibility inferred from version; individual capabilities are not verified.',
    DownstreamAuthContract.unknown =>
      'Unverified compatibility: supported credential contracts are stable v0.10.4–v0.10.x '
          'and stable v0.11.x. RC/dev, other versions and missing version endpoints remain unknown. '
          'Basic management remains available; credential changes and version-specific controls '
          'are disabled rather than guessing the wire schema.',
  };

  bool get supportsV011Features =>
      downstreamAuthContract == DownstreamAuthContract.nestedAuth;
}
