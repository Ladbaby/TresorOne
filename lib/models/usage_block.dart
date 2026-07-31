import 'package:json_annotation/json_annotation.dart';

part 'usage_block.g.dart';

/// Token usage block attached to a log entry when the daemon was able
/// to extract a recognised usage shape from the downstream response.
///
/// Mirrors the Go engine's `UsageBlock` (see `internal/engine/usage.go`
/// in the upstream Tresor repo) and the web UI's `normalizeUsage`
/// helper, so the Logs tab and the Inspect view compute the cache-hit
/// rate from the same fields.
///
/// All fields are nullable because the block is populated sparsely
/// across multiple SSE events: the Anthropic protocol spreads the
/// final usage across `message_start` (input_tokens + cache_read) and
/// `message_delta` (cache_creation + output_tokens), and the server
/// merges whichever fields each event supplied.
@JsonSerializable()
class UsageBlock {
  @JsonKey(name: 'input_tokens')
  final int? inputTokens;

  @JsonKey(name: 'output_tokens')
  final int? outputTokens;

  @JsonKey(name: 'cache_creation_input_tokens')
  final int? cacheCreationTokens;

  @JsonKey(name: 'cache_read_input_tokens')
  final int? cacheReadTokens;

  @JsonKey(name: 'cached_tokens')
  final int? cachedTokens;

  const UsageBlock({
    this.inputTokens,
    this.outputTokens,
    this.cacheCreationTokens,
    this.cacheReadTokens,
    this.cachedTokens,
  });

  factory UsageBlock.fromJson(Map<String, dynamic> json) =>
      _$UsageBlockFromJson(json);

  Map<String, dynamic> toJson() => _$UsageBlockToJson(this);

  /// Total number of prompt-cache tokens served from cache on this
  /// request, unifying Anthropic (`cache_read_input_tokens`) and
  /// OpenAI (`cached_tokens`) shapes.
  int get cachedTotal {
    var n = 0;
    if (cacheReadTokens != null) n += cacheReadTokens!;
    if (cachedTokens != null) n += cachedTokens!;
    return n;
  }

  /// Compute the cache-hit rate as a fraction in [0.0, 1.0].
  ///
  /// Returns `null` when no cache-relevant field is present (the
  /// caller should render "cache N/A" in that case). 0% is a real
  /// answer when the upstream reported zero cache hits.
  ///
  /// The denominator logic mirrors the upstream Go engine:
  ///
  /// - **OpenAI / Gemini** (when `cached_tokens` AND `input_tokens`
  ///   are present): `cached_tokens / input_tokens` — OpenAI's
  ///   `prompt_tokens` already counts the cached portion, so the
  ///   denominator is just the prompt size.
  /// - **Anthropic** (default): `cached_total / (input_tokens +
  ///   cached_total + cache_creation_input_tokens)` — every token
  ///   had to be processed one way or another, and the cached
  ///   portion reflects hits.
  double? cacheHitRate() {
    final hasAnyCacheField =
        cacheReadTokens != null || cachedTokens != null;
    if (!hasAnyCacheField) return null;

    final cached = cachedTotal;
    if (cached < 0) return null;

    if (cachedTokens != null && inputTokens != null) {
      // OpenAI-style. The denominator is just the prompt size.
      final denom = inputTokens!.toDouble();
      if (denom <= 0) return null;
      return cachedTokens! / denom;
    }

    final input = inputTokens ?? 0;
    final creation = cacheCreationTokens ?? 0;
    final denom = cached.toDouble() + input.toDouble() + creation.toDouble();
    if (denom <= 0) return null;
    return cached / denom;
  }
}
