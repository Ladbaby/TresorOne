import 'package:json_annotation/json_annotation.dart';

import 'usage_block.dart';

part 'log_entry.g.dart';

/// Represents a single log entry from Tresor.
@JsonSerializable(explicitToJson: true)
class LogEntry {
  @JsonKey(name: 'id', fromJson: _idFromJson)
  final int id;
  final DateTime timestamp;
  final String method;
  final String path;
  final String model;
  @JsonKey(name: 'resolved_model')
  final String? resolvedModel;
  @JsonKey(name: 'downstream_id')
  final String? downstreamId;
  @JsonKey(name: 'downstream_name')
  final String? downstreamName;
  @JsonKey(name: 'alias_group')
  final String? aliasGroup;
  @JsonKey(name: 'rule_ids')
  final List<String> ruleIds;
  @JsonKey(name: 'status', fromJson: _intFromJson)
  final int status;
  @JsonKey(
    name: 'duration',
    fromJson: _durationFromJson,
    toJson: _durationToJson,
  )
  final double duration;
  final String? error;
  @JsonKey(name: 'level', includeIfNull: false)
  final String? level;
  @JsonKey(name: 'message', includeIfNull: false)
  final String? message;
  @JsonKey(name: 'usage', includeIfNull: false)
  final UsageBlock? usage;

  /// Stage-prefixed failure reason on integration entries, e.g.
  /// `request:empty_body` or `route:unsupported_method_path_or_codec`. It is
  /// finer-grained than [error], so the list shows it as the failure reason when
  /// present.
  @JsonKey(name: 'diagnostic', includeIfNull: false)
  final String? diagnostic;

  /// `"task"` on integration task summaries. The usage on such an entry repeats
  /// the underlying generations, so decode speed must not be rendered for it.
  @JsonKey(name: 'usage_scope', includeIfNull: false)
  final String? usageScope;
  @JsonKey(name: 'decode_tokens')
  final int? decodeTokens;
  @JsonKey(name: 'decode_duration_ms')
  final double? decodeDurationMs;
  @JsonKey(name: 'decode_tokens_per_second')
  final double? decodeTokensPerSecond;
  @JsonKey(name: 'decode_unavailable_reason')
  final String? decodeUnavailableReason;

  const LogEntry({
    required this.id,
    required this.timestamp,
    required this.method,
    required this.path,
    required this.model,
    this.resolvedModel,
    this.downstreamId,
    this.downstreamName,
    this.aliasGroup,
    this.ruleIds = const [],
    required this.status,
    required this.duration,
    this.error,
    this.level,
    this.message,
    this.usage,
    this.diagnostic,
    this.usageScope,
    this.decodeTokens,
    this.decodeDurationMs,
    this.decodeTokensPerSecond,
    this.decodeUnavailableReason,
  });

  factory LogEntry.fromJson(Map<String, dynamic> json) =>
      _$LogEntryFromJson(json);

  Map<String, dynamic> toJson() => _$LogEntryToJson(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is LogEntry && other.id == id && other.timestamp == timestamp;
  }

  @override
  int get hashCode => Object.hash(id, timestamp);
}

/// Parse a JSON value into an `int`, tolerating `null`, missing keys,
/// or stringified numbers. Tresor occasionally emits a `null` for fields
/// like `id`, `status`, or `duration` for placeholder / system-message
/// log entries that have not yet completed. Throwing here would crash
/// the SSE stream and freeze the Logs tab forever.
///
/// We prefer `0` to throwing so the stream stays alive and the entry
/// still renders (the UI surfaces `0` as a placeholder; the entry's
/// `message` / `level` fields, if present, give it context).
int _idFromJson(dynamic json) {
  if (json == null) return 0;
  if (json is num) return json.toInt();
  if (json is String) return int.tryParse(json) ?? 0;
  return 0;
}

/// Same defensive parsing as `_idFromJson`, for `status`.
int _intFromJson(dynamic json) {
  if (json == null) return 0;
  if (json is num) return json.toInt();
  if (json is String) return int.tryParse(json) ?? 0;
  return 0;
}

/// Convert raw duration from milliseconds (API) to seconds (model).
///
/// Tolerates `null` / missing values (treated as 0) so the SSE stream
/// keeps flowing when the server emits a placeholder entry without a
/// duration. Without this, a single `null` value aborts the entire
/// frame's deserialization and freezes the Logs tab until the user
/// reconnects manually.
double _durationFromJson(dynamic json) {
  if (json == null) return 0.0;
  if (json is num) return json.toDouble() / 1000.0;
  if (json is String) return double.tryParse(json) ?? 0.0;
  return 0.0;
}

/// Convert duration from seconds (model) to milliseconds (API).
double _durationToJson(double value) => value * 1000.0;
