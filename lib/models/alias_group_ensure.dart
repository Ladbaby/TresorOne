/// Outcome of `POST /api/downstreams/{id}/models/alias-group`, the endpoint
/// that makes routing explicit for a model ID several providers list.
///
/// Mirrors `store.EnsureResult` in the Tresor Go daemon
/// (`internal/store/alias_shared.go`). The daemon creates (or extends) an
/// alias group named after the model so its active option — rather than an
/// implicit provider-creation-order race — decides which provider answers.
///
/// Only [didCreate] and [didExtend] are worth telling the user about; every
/// other status means the group already covered the model, or there was
/// nothing to disambiguate.
class EnsureAliasGroupResult {
  /// The raw wire status. Kept as a plain string so a daemon that grows a new
  /// status value never crashes this client; read [didCreate]/[didExtend]
  /// rather than comparing against [status] directly.
  final String status;

  /// The alias group name, which is the model ID itself.
  final String group;

  /// Alias ID of the option left active after the call. Only set when the
  /// group was created, or when an inert group was healed.
  final String? activeOptionId;

  /// Providers appended as inactive options to an existing group.
  final List<String> addedDownstreamIds;

  const EnsureAliasGroupResult({
    required this.status,
    this.group = '',
    this.activeOptionId,
    this.addedDownstreamIds = const <String>[],
  });

  /// A group was created with today's winner active.
  static const String statusCreated = 'created';

  /// Missing providers were appended to an existing group as inactive options.
  static const String statusExtended = 'extended';

  bool get didCreate => status == statusCreated;
  bool get didExtend => status == statusExtended;

  factory EnsureAliasGroupResult.fromJson(Map<String, dynamic> json) {
    final added = json['added_downstream_ids'] as List<dynamic>?;
    return EnsureAliasGroupResult(
      status: json['status'] as String? ?? '',
      group: json['group'] as String? ?? '',
      activeOptionId: json['active_option_id'] as String?,
      addedDownstreamIds:
          added?.whereType<String>().toList(growable: false) ??
          const <String>[],
    );
  }
}
