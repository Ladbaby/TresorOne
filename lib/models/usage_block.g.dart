// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'usage_block.dart';

// **************************************************************************
// JsonSerializableGenerator
// **************************************************************************

UsageBlock _$UsageBlockFromJson(Map<String, dynamic> json) => UsageBlock(
  inputTokens: (json['input_tokens'] as num?)?.toInt(),
  outputTokens: (json['output_tokens'] as num?)?.toInt(),
  cacheCreationTokens: (json['cache_creation_input_tokens'] as num?)?.toInt(),
  cacheReadTokens: (json['cache_read_input_tokens'] as num?)?.toInt(),
  cachedTokens: (json['cached_tokens'] as num?)?.toInt(),
);

Map<String, dynamic> _$UsageBlockToJson(UsageBlock instance) =>
    <String, dynamic>{
      'input_tokens': instance.inputTokens,
      'output_tokens': instance.outputTokens,
      'cache_creation_input_tokens': instance.cacheCreationTokens,
      'cache_read_input_tokens': instance.cacheReadTokens,
      'cached_tokens': instance.cachedTokens,
    };
