import 'package:json_annotation/json_annotation.dart';

import 'usage_block.dart';

part 'log_entry.g.dart';

/// Represents a single log entry from Tresor.
@JsonSerializable(explicitToJson: true)
class LogEntry {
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

/// Convert raw duration from milliseconds (API) to seconds (model).
double _durationFromJson(dynamic json) => (json as num).toDouble() / 1000.0;

/// Convert duration from seconds (model) to milliseconds (API).
double _durationToJson(double value) => value * 1000.0;
