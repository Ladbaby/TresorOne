import 'package:json_annotation/json_annotation.dart';

part 'log_entry.g.dart';

/// Represents a single log entry from Tresor.
@JsonSerializable()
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
  final double duration;
  final String? error;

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
  });

  factory LogEntry.fromJson(Map<String, dynamic> json) =>
      _$LogEntryFromJson(json);

  Map<String, dynamic> toJson() => _$LogEntryToJson(this);
}
