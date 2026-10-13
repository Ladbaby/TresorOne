import 'package:json_annotation/json_annotation.dart';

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
  });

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
