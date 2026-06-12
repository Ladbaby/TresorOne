import 'package:json_annotation/json_annotation.dart';

part 'downstream.g.dart';

/// Represents a downstream LLM provider configured in Tresor.
@JsonSerializable()
class Downstream {
  final String id;
  final String name;
  @JsonKey(name: 'base_url')
  final String baseUrl;
  @JsonKey(name: 'api_key')
  final String? apiKey;
  @JsonKey(name: 'api_formats')
  final List<String> apiFormats;
  @JsonKey(name: 'output_model_ids')
  final List<String> outputModelIds;
  @JsonKey(name: 'created_at')
  final DateTime createdAt;

  const Downstream({
    required this.id,
    required this.name,
    required this.baseUrl,
    this.apiKey,
    this.apiFormats = const [],
    this.outputModelIds = const [],
    required this.createdAt,
  });

  factory Downstream.fromJson(Map<String, dynamic> json) =>
      _$DownstreamFromJson(json);

  Map<String, dynamic> toJson() => _$DownstreamToJson(this);

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is Downstream &&
        other.id == id &&
        other.name == name &&
        other.baseUrl == baseUrl &&
        other.apiKey == apiKey &&
        other.createdAt == createdAt;
  }

  @override
  int get hashCode => Object.hash(id, name, baseUrl);

  Downstream copyWith({
    String? id,
    String? name,
    String? baseUrl,
    String? apiKey,
    List<String>? apiFormats,
    List<String>? outputModelIds,
    DateTime? createdAt,
  }) {
    return Downstream(
      id: id ?? this.id,
      name: name ?? this.name,
      baseUrl: baseUrl ?? this.baseUrl,
      apiKey: apiKey ?? this.apiKey,
      apiFormats: apiFormats ?? this.apiFormats,
      outputModelIds: outputModelIds ?? this.outputModelIds,
      createdAt: createdAt ?? this.createdAt,
    );
  }
}
