import 'package:flutter/foundation.dart';
import 'package:json_annotation/json_annotation.dart';

import 'usage_block.dart';

part 'log_inspect.g.dart';

/// Captured pre-plugin request/response body for a single log entry.
/// Returned by GET /api/logs/{id}/inspect.
@JsonSerializable()
class LogInspect {
  final int id;
  final String timestamp;
  final String path;
  final String method;
  final String? model;
  @JsonKey(name: 'resolved_model')
  final String? resolvedModel;
  @JsonKey(name: 'downstream_id')
  final String? downstreamId;
  @JsonKey(name: 'downstream_name')
  final String? downstreamName;
  @JsonKey(name: 'client_ip')
  final String? clientIp;
  final int? status;
  @JsonKey(name: 'decode_tokens')
  final int? decodeTokens;
  @JsonKey(name: 'decode_duration_ms')
  final double? decodeDurationMs;
  @JsonKey(name: 'decode_tokens_per_second')
  final double? decodeTokensPerSecond;
  @JsonKey(name: 'decode_unavailable_reason')
  final String? decodeUnavailableReason;
  final LogInspectBody request;
  final LogInspectBody response;

  /// Request usage recorded independently of the captured body. A streamed
  /// response often has no usage block inside the body, so this is the only
  /// source for token counts; the daemon's own inspector renders it as
  /// `usage || metadata.usage`.
  @JsonKey(name: 'usage', fromJson: _usageFromJson, includeToJson: false)
  final UsageBlock? usage;

  /// `"task"` on integration summaries: the usage is repeated from the
  /// generations below and must not be counted twice.
  @JsonKey(name: 'usage_scope', includeIfNull: false)
  final String? usageScope;

  /// Managed tool-loop events. Only present for integration requests.
  @JsonKey(name: 'flow', fromJson: _flowFromJson, includeToJson: false)
  final List<LogFlowEvent>? flow;
  @JsonKey(name: 'flow_truncated', includeIfNull: false)
  final bool? flowTruncated;
  @JsonKey(name: 'task_id', includeIfNull: false)
  final String? taskId;
  @JsonKey(name: 'execution_id', includeIfNull: false)
  final String? executionId;
  @JsonKey(name: 'inference_id', includeIfNull: false)
  final String? inferenceId;

  const LogInspect({
    required this.id,
    required this.timestamp,
    required this.path,
    required this.method,
    this.model,
    this.resolvedModel,
    this.downstreamId,
    this.downstreamName,
    this.clientIp,
    this.status,
    this.decodeTokens,
    this.decodeDurationMs,
    this.decodeTokensPerSecond,
    this.decodeUnavailableReason,
    required this.request,
    required this.response,
    this.usage,
    this.usageScope,
    this.flow,
    this.flowTruncated,
    this.taskId,
    this.executionId,
    this.inferenceId,
  });

  /// True when this is an integration (managed tool-loop) summary rather than a
  /// single downstream request.
  bool get isIntegration =>
      usageScope == 'task' || (flow != null && flow!.isNotEmpty);

  factory LogInspect.fromJson(Map<String, dynamic> json) =>
      _$LogInspectFromJson(json);

  Map<String, dynamic> toJson() => _$LogInspectToJson(this);
}

/// One half of the inspect response (request or response). Body is the
/// raw wire bytes as a string; ContentType comes from the originating
/// HTTP headers; Truncated is true if the server-side capture buffer
/// cut the body off.
@JsonSerializable()
class LogInspectBody {
  @JsonKey(name: 'content_type')
  final String? contentType;
  final String? body;
  @JsonKey(name: 'truncated', includeIfNull: false)
  final bool? truncated;

  const LogInspectBody({this.contentType, this.body, this.truncated});

  factory LogInspectBody.fromJson(Map<String, dynamic> json) =>
      _$LogInspectBodyFromJson(json);

  Map<String, dynamic> toJson() => _$LogInspectBodyToJson(this);
}

/// One event of an integration request's managed tool loop.
///
/// Unlike [LogInspectBody], the body here is a bare string and the content type
/// travels on the event itself, because one flow interleaves bodies of different
/// shapes (JSON requests/responses and plain tool text).
///
/// Decoded leniently: an event whose [kind] is unknown, or that carries nothing
/// renderable, is dropped rather than failing the whole inspect response.
class LogFlowEvent {
  /// One of `generation_request`, `generation_response`, `tool_result`,
  /// `tool_call`, `recovery`, `error`.
  final String kind;

  /// 1-based round number. Generation events of the same round share it.
  final int generation;
  final String? toolName;
  final String? callId;
  final int? status;
  final String? contentType;
  final String? body;
  final String? error;
  final bool replayed;
  final bool truncated;

  const LogFlowEvent({
    required this.kind,
    this.generation = 0,
    this.toolName,
    this.callId,
    this.status,
    this.contentType,
    this.body,
    this.error,
    this.replayed = false,
    this.truncated = false,
  });

  static const generationRequest = 'generation_request';
  static const generationResponse = 'generation_response';
  static const toolResult = 'tool_result';
  static const toolCall = 'tool_call';
  static const recovery = 'recovery';
  static const errorKind = 'error';

  /// Kinds the daemon's inspector renders. `tool_call`, `recovery` and replayed
  /// events are deliberately excluded — the tool call is already visible in the
  /// generation request, and recoveries are transport detail.
  static const renderedKinds = {
    generationRequest,
    generationResponse,
    toolResult,
  };

  factory LogFlowEvent.fromJson(Map<String, dynamic> json) => LogFlowEvent(
    kind: json['kind'] as String? ?? '',
    generation: switch (json['generation']) {
      final int value => value,
      final String value => int.tryParse(value) ?? 0,
      _ => 0,
    },
    toolName: json['tool_name'] as String?,
    callId: json['call_id'] as String?,
    status: switch (json['status']) {
      final int value => value,
      final String value => int.tryParse(value),
      _ => null,
    },
    contentType: json['content_type'] as String?,
    body: json['body'] as String?,
    error: json['error'] as String?,
    replayed: json['replayed'] == true,
    truncated: json['truncated'] == true,
  );

  Map<String, dynamic> toJson() => {
    'kind': kind,
    'generation': generation,
    if (toolName != null) 'tool_name': toolName,
    if (callId != null) 'call_id': callId,
    if (status != null) 'status': status,
    if (contentType != null) 'content_type': contentType,
    if (body != null) 'body': body,
    if (error != null) 'error': error,
    if (replayed) 'replayed': replayed,
    if (truncated) 'truncated': truncated,
  };

  @override
  bool operator ==(Object other) =>
      other is LogFlowEvent &&
      other.kind == kind &&
      other.generation == generation &&
      other.toolName == toolName &&
      other.callId == callId &&
      other.status == status &&
      other.contentType == contentType &&
      other.body == body &&
      other.error == error &&
      other.replayed == replayed &&
      other.truncated == truncated;

  @override
  int get hashCode => Object.hash(
    kind,
    generation,
    toolName,
    callId,
    status,
    contentType,
    body,
    error,
    replayed,
    truncated,
  );
}

/// Tolerates a flow whose entries are not all objects: a malformed event is
/// dropped so the rest of the execution still renders.
List<LogFlowEvent>? _flowFromJson(Object? raw) {
  if (raw is! List) return null;
  return [
    for (final item in raw)
      if (item is Map) LogFlowEvent.fromJson(Map<String, dynamic>.from(item)),
  ];
}

/// Tolerates a missing, null or oddly shaped usage block: the inspect response
/// omits it when the daemon recorded none, and a partial capture can carry a
/// shape the typed model does not expect.
UsageBlock? _usageFromJson(Object? raw) {
  if (raw is! Map) return null;
  try {
    return UsageBlock.fromJson(Map<String, dynamic>.from(raw));
  } catch (error, stack) {
    debugPrint('Dropping unreadable inspect usage: $error\n$stack');
    return null;
  }
}
