import 'package:json_annotation/json_annotation.dart';

part 'downstream.g.dart';

/// Represents a downstream LLM provider configured in Tresor.
@JsonSerializable()
class Downstream {
  final String id;
  final String name;
  final String baseUrl;
  final String? apiKey;
  final List<String> apiFormats;
  final List<String> outputModelIds;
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
