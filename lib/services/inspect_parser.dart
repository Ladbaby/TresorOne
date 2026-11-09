import 'dart:convert';

/// Parsed-view data model for the log inspect modal.
///
/// Mirrors the shape produced by Tresor's web UI
/// (`internal/api/web/app.js` + `sse-reassembler.js`) so the Flutter
/// renderer can walk a single canonical structure regardless of the
/// wire format (OpenAI Chat Completions, OpenAI Responses, Anthropic,
/// Gemini).

/// Token usage, normalised across all four formats.
class ParsedUsage {
  // Null means the provider did not report the count; zero is a known count.
  final int? inputTokens;
  final int? outputTokens;
  final int? cacheReadInputTokens;

  const ParsedUsage({
    required this.inputTokens,
    required this.outputTokens,
    required this.cacheReadInputTokens,
  });
}

/// One block inside a message content array (or a bare string body).
sealed class ParsedContentBlock {
  const ParsedContentBlock();
}

class TextBlock extends ParsedContentBlock {
  final String text;
  const TextBlock(this.text);
}

class ThinkingBlock extends ParsedContentBlock {
  final String thinking;
  const ThinkingBlock(this.thinking);
}

class ToolUseBlock extends ParsedContentBlock {
  final String id;
  final String name;
  final Object? input; // parsed JSON or raw string during streaming
  const ToolUseBlock({
    required this.id,
    required this.name,
    required this.input,
  });
}

class ToolResultBlock extends ParsedContentBlock {
  final String toolUseId;
  final bool isError;
  // Content can be: null, a string, or a list of structured blocks
  // (string entries or {type:'text',...} / {type:'image',...} dicts).
  final Object? content;
  const ToolResultBlock({
    required this.toolUseId,
    required this.isError,
    required this.content,
  });
}

class ImageBlock extends ParsedContentBlock {
  final String? url;
  const ImageBlock(this.url);
}

/// A parsed Claude Code-style injected wrapper block
/// (`<system-reminder>`, `<local-command-caveat>`, etc.).
class SystemReminderBlock extends ParsedContentBlock {
  final String tag;
  final String label;
  final String text;
  const SystemReminderBlock({
    required this.tag,
    required this.label,
    required this.text,
  });
}

/// A block we don't know how to render directly — shown as JSON.
class RawBlock extends ParsedContentBlock {
  final Object value;
  const RawBlock(this.value);
}

/// A normalised message in a conversation.
class ParsedMessage {
  final String role; // 'system' | 'user' | 'assistant' | 'tool'
  // Content is a list of content blocks OR (rare) a single string.
  // Nullable because OpenAI Chat assistant turns that only call tools send
  // `"content": null`; the daemon's normaliser keeps it nullable for the same
  // reason, and the renderer folds [toolCalls] in at draw time.
  final Object? content;
  final String? stopReason;
  final String? finishReason;
  final String? status; // OpenAI Responses uses status, others use stop/finish
  final ParsedUsage? usage;

  /// OpenAI Chat sibling arrays that carry the tool interaction instead of
  /// `content`: `tool_calls` on the assistant turn and `tool_call_id` on the
  /// following `role:"tool"` result. Dropping them made assistant turns render
  /// as "(empty)" in the daemon's inspector, so they travel with the message.
  final Object? toolCalls;
  final String? toolCallId;

  const ParsedMessage({
    required this.role,
    required this.content,
    this.stopReason,
    this.finishReason,
    this.status,
    this.usage,
    this.toolCalls,
    this.toolCallId,
  });
}

/// A tool definition, normalised across the four formats.
class ParsedTool {
  final String name;
  final String description;
  final Object? schema;
  final Object raw;
  const ParsedTool({
    required this.name,
    required this.description,
    required this.schema,
    required this.raw,
  });
}

/// What the request side becomes after parsing. The renderer walks
/// sections in order: tools / system / messages / [json catch-all].
sealed class InspectSection {
  const InspectSection();
}

class SystemSection extends InspectSection {
  final List<ParsedContentBlock> content;
  const SystemSection(this.content);
}

class ToolsSection extends InspectSection {
  final List<ParsedTool> tools;
  const ToolsSection(this.tools);
}

class MessagesSection extends InspectSection {
  final List<ParsedMessage> messages;
  final ParsedUsage? usage;
  const MessagesSection(this.messages, {this.usage});
}

class JsonSection extends InspectSection {
  final String label;
  final Object value;
  const JsonSection(this.label, this.value);
}

/// The result of parsing a single request body.
class ParsedRequest {
  final String format;
  final List<InspectSection> sections;
  // Flat message list for callers that don't know about sections
  // (kept for back-compat with the response renderer).
  final List<ParsedMessage> messages;
  const ParsedRequest({
    required this.format,
    required this.sections,
    required this.messages,
  });
}

/// The result of parsing a single response body.
class ParsedResponse {
  final String format;
  final ParsedMessage message;
  final ParsedUsage? usage;
  const ParsedResponse({
    required this.format,
    required this.message,
    this.usage,
  });
}

// ============================================================================
// Format detection
// ============================================================================

/// Detect the API format from the URL path and the body shape.
///
/// Body-shape takes priority over URL path because:
///   - For RESPONSE bodies: the URL path is the client's path
///     (e.g. /v1/responses) but the body is whatever the downstream
///     produced. When an auto-translator rewrites requests/responses
///     between formats, the URL may say /v1/responses but the body is
///     Chat Completions-shape (choices[]), and vice versa.
///   - For REQUEST bodies: content shape is what we actually need to
///     normalise.
String? detectFormat(String? path, Map<String, dynamic>? body) {
  // Anthropic and Gemini: URL path is unambiguous (their SDKs only post
  // to those endpoints), so we let path win here.
  if (path != null && path.contains('/v1/messages')) return 'anthropic';
  if (path != null && path.startsWith('/v1beta/')) return 'gemini';

  if (body != null) {
    if (body['messages'] is List) return 'chat_completions';
    if (body['system'] is String && body['messages'] is List) {
      return 'anthropic';
    }
    if (body['contents'] is List) return 'gemini';
    if (body['input'] is List) return 'responses';
    if (body['choices'] is List) return 'chat_completions';
    if (body['candidates'] is List) return 'gemini';
    final obj = body['object'];
    if (body['output'] is List && obj == 'response') return 'responses';
    final role = body['role'];
    if (body['content'] is List &&
        (role == 'assistant' || role == 'user' || role == 'system')) {
      return 'anthropic';
    }
  }

  if (path != null && path.contains('/v1/responses')) return 'responses';

  return null;
}

// Re-key a jsonDecode result into a `Map<String, dynamic>`. jsonDecode
// returns `Map<String, dynamic>` for top-level objects but nested maps
// come back as `Map<dynamic, dynamic>`; the parser needs typed maps so
// it can assign to internal `Map<String, dynamic>` slots.
Map<String, dynamic> _asStringMap(Map m) =>
    m.map((k, v) => MapEntry(k.toString(), v));

// ----------------------------------------------------------------------------
// Lenient field coercion
// ----------------------------------------------------------------------------
//
// The daemon's web UI reads captured bodies with plain JS, where
// `m.role || 'user'` accepts any type and `12.0` is a number. Dart's `as
// String?` / `as int?` are *casts*, not conversions: they throw a TypeError on
// a value of the wrong type, and a throw inside `build` makes Flutter paint its
// gray ErrorWidget in release builds — the inspector disappears entirely.
//
// A capture is verbatim wire data from arbitrary providers and proxies, so a
// mistyped field is normal input here, not programmer error: some gateways emit
// token counts as JSON floats, and a provider echoing `finish_reason: 3` should
// degrade to "no finish reason", not blank the whole Inspect modal.
//
// These helpers coerce instead of asserting, matching the daemon's behaviour.

/// Read [value] as a String, coercing numbers/bools to their text form.
/// Returns null for null and for collection values (which have no meaningful
/// single-line text form).
String? asString(Object? value) {
  if (value == null) return null;
  if (value is String) return value;
  if (value is num || value is bool) return value.toString();
  return null;
}

/// Read [value] as an int, truncating doubles the way the daemon's `asInt64`
/// does. Returns null when the value is not numeric.
int? asInt(Object? value) {
  if (value == null) return null;
  if (value is int) return value;
  if (value is num) return value.toInt();
  if (value is String) return num.tryParse(value)?.toInt();
  return null;
}

// ============================================================================
// Request normaliser
// ============================================================================

class _NormalisedRequest {
  final List<TextBlock>? system; // null when no system block
  final List<ParsedMessage> messages;
  const _NormalisedRequest(this.system, this.messages);
}

_NormalisedRequest? _normaliseRequest(
  Map<String, dynamic> body,
  String format,
) {
  switch (format) {
    case 'chat_completions':
      return _normaliseChatRequest(body);
    case 'responses':
      return _normaliseResponsesRequest(body);
    case 'anthropic':
      return _normaliseAnthropicRequest(body);
    case 'gemini':
      return _normaliseGeminiRequest(body);
    default:
      return null;
  }
}

_NormalisedRequest _normaliseChatRequest(Map<String, dynamic> body) {
  // OpenAI Chat uses messages with role="system" rather than a top-level
  // system field. Lift system-role messages out of the conversation
  // into a list of {type:'text', text} blocks so the renderer doesn't
  // have to JSON.stringify the array.
  final messages = <ParsedMessage>[];
  final sysBlocks = <TextBlock>[];
  for (final m in (body['messages'] as List? ?? const [])) {
    if (m is! Map) continue;
    if (m['role'] == 'system') {
      _appendSystemContent(sysBlocks, m['content']);
      continue;
    }
    messages.add(
      ParsedMessage(
        role: (asString(m['role'])) ?? 'user',
        content: m['content'],
        // Preserve tool-call semantics so the renderer can show them:
        // assistant turns carry a sibling tool_calls array (content is
        // often empty or null), and role:"tool" results carry
        // tool_call_id as the link back to the matching call.
        toolCalls: m['tool_calls'],
        toolCallId: asString(m['tool_call_id']),
      ),
    );
  }
  return _NormalisedRequest(sysBlocks.isEmpty ? null : sysBlocks, messages);
}

void _appendSystemContent(List<TextBlock> out, Object? content) {
  if (content == null) return;
  if (content is String) {
    if (content.isNotEmpty) out.add(TextBlock(content));
    return;
  }
  if (content is List) {
    for (final b in content) {
      if (b == null) continue;
      if (b is String) {
        if (b.isNotEmpty) out.add(TextBlock(b));
      } else if (b is Map) {
        out.add(TextBlock((asString(b['text'])) ?? ''));
      }
    }
    return;
  }
  if (content is Map) {
    out.add(TextBlock((asString(content['text'])) ?? ''));
    return;
  }
  out.add(TextBlock(content.toString()));
}

_NormalisedRequest _normaliseResponsesRequest(Map<String, dynamic> body) {
  // instructions can be a string or a list of structured blocks.
  final sysBlocks = _normaliseInstructionsField(body['instructions']);
  final messages = <ParsedMessage>[];
  for (final item in (body['input'] as List? ?? const [])) {
    if (item is! Map) continue;
    final t = item['type'];
    if (t == null || t == 'message') {
      messages.add(
        ParsedMessage(
          role: (asString(item['role'])) ?? 'user',
          content: _extractResponsesContent(item['content']),
        ),
      );
    } else if (t == 'function_call' || t == 'function_call_output') {
      // Tool calls/results appear as their own items. Roll them into a
      // single tool message so the canonical list keeps its role variety.
      messages.add(ParsedMessage(role: 'tool', content: item));
    } else {
      messages.add(
        ParsedMessage(role: (asString(item['role'])) ?? 'user', content: item),
      );
    }
  }
  return _NormalisedRequest(sysBlocks, messages);
}

Object _extractResponsesContent(Object? content) {
  if (content is String) return content;
  if (content is! List) return content ?? '';
  return content.map((p) {
    if (p is! Map) return p;
    final t = p['type'];
    if (t == 'input_text' || t == 'output_text') {
      return {'type': 'text', 'text': (asString(p['text'])) ?? ''};
    }
    if (t == 'input_image' || t == 'image') {
      // Responses API carries the reference in `image_url`, which is either a
      // bare `data:` URI or an object wrapping one.
      return {'type': 'image', 'url': resolveImageReference(p) ?? ''};
    }
    return p;
  }).toList();
}

List<TextBlock>? _normaliseInstructionsField(Object? instructions) {
  if (instructions == null) return null;
  if (instructions is String) {
    return instructions.isEmpty ? null : [TextBlock(instructions)];
  }
  if (instructions is List) {
    final out = <TextBlock>[];
    for (final b in instructions) {
      if (b == null) continue;
      if (b is String) {
        if (b.isNotEmpty) out.add(TextBlock(b));
      } else if (b is Map) {
        out.add(TextBlock((asString(b['text'])) ?? ''));
      }
    }
    return out.isEmpty ? null : out;
  }
  return [TextBlock(instructions.toString())];
}

_NormalisedRequest _normaliseAnthropicRequest(Map<String, dynamic> body) {
  return _NormalisedRequest(
    _normaliseAnthropicSystem(body['system']),
    ((body['messages'] as List?) ?? const [])
        .whereType<Map>()
        .map(
          (m) => ParsedMessage(
            role: (asString(m['role'])) ?? 'user',
            content: m['content'],
          ),
        )
        .toList(),
  );
}

List<TextBlock>? _normaliseAnthropicSystem(Object? system) {
  if (system == null) return null;
  if (system is String) return [TextBlock(system)];
  if (system is List) {
    return system
        .whereType<Map>()
        .map((b) => TextBlock((asString(b['text'])) ?? ''))
        .toList();
  }
  return [TextBlock(system.toString())];
}

_NormalisedRequest _normaliseGeminiRequest(Map<String, dynamic> body) {
  final sysInst = body['systemInstruction'] ?? body['system_instruction'];
  List<TextBlock>? sys;
  if (sysInst is Map) {
    final parts = sysInst['parts'];
    if (parts is List) {
      sys = parts
          .whereType<Map>()
          .map((p) => TextBlock((asString(p['text'])) ?? ''))
          .where((b) => b.text.isNotEmpty)
          .toList();
    }
  }
  final messages = ((body['contents'] as List?) ?? const [])
      .whereType<Map>()
      .map((c) {
        final role = c['role'] == 'model'
            ? 'assistant'
            : (asString(c['role'])) ?? 'user';
        return ParsedMessage(role: role, content: c['parts'] ?? const []);
      })
      .toList();
  return _NormalisedRequest(sys, messages);
}

// ============================================================================
// Response normaliser
// ============================================================================

ParsedResponse? _normaliseResponse(Map<String, dynamic> body, String format) {
  switch (format) {
    case 'chat_completions':
      return _normaliseChatResponse(body);
    case 'responses':
      return _normaliseResponsesResponse(body);
    case 'anthropic':
      return _normaliseAnthropicResponse(body);
    case 'gemini':
      return _normaliseGeminiResponse(body);
    default:
      return null;
  }
}

ParsedResponse? _normaliseChatResponse(Map<String, dynamic> body) {
  final choices = body['choices'];
  if (choices is! List || choices.isEmpty) return null;
  final choice = choices.first;
  if (choice is! Map) return null;
  final msg = choice['message'];
  if (msg is! Map) return null;
  final blocks = <ParsedContentBlock>[];
  if (msg['reasoning_content'] is String &&
      (msg['reasoning_content'] as String).isNotEmpty) {
    blocks.insert(0, ThinkingBlock(msg['reasoning_content'] as String));
  }
  if (msg['content'] is String && (msg['content'] as String).isNotEmpty) {
    blocks.add(TextBlock(msg['content'] as String));
  }
  final toolCalls = msg['tool_calls'];
  if (toolCalls is List) {
    for (final tc in toolCalls) {
      if (tc is! Map) continue;
      final fn = tc['function'];
      // Keep the wire-format arguments string on failure so the
      // inspector doesn't silently rewrap a partial stream into
      // `{"arguments": "..."}` — operators need to see what's actually
      // on the wire.
      Object? input = <String, dynamic>{};
      String? rawArgs;
      if (fn is Map && fn['arguments'] is String) {
        rawArgs = fn['arguments'] as String;
        try {
          final decoded = jsonDecode(rawArgs);
          if (decoded is Map) {
            input = decoded.cast<String, dynamic>();
          } else {
            input = {'value': decoded};
          }
        } catch (_) {
          input = rawArgs;
        }
      }
      blocks.add(
        ToolUseBlock(
          id: (asString(tc['id'])) ?? '',
          name: (asString(fn is Map ? fn['name'] : null)) ?? 'tool_use',
          input: input,
        ),
      );
    }
  }
  return ParsedResponse(
    format: 'chat_completions',
    message: ParsedMessage(
      role: 'assistant',
      content: blocks,
      finishReason: asString(choice['finish_reason']),
      usage: _normaliseUsage(body['usage']),
    ),
    usage: _normaliseUsage(body['usage']),
  );
}

ParsedResponse? _normaliseResponsesResponse(Map<String, dynamic> body) {
  final blocks = <ParsedContentBlock>[];
  final output = body['output'];
  if (output is List) {
    for (final item in output) {
      if (item is! Map) {
        if (item != null) blocks.add(RawBlock(item));
        continue;
      }
      final t = item['type'];
      if (t == 'message' && item['content'] is List) {
        for (final p in item['content'] as List) {
          if (p is Map && p['type'] == 'output_text') {
            blocks.add(TextBlock((asString(p['text'])) ?? ''));
          } else if (p != null) {
            blocks.add(RawBlock(p));
          }
        }
      } else if (t == 'reasoning') {
        // Prefer readable summaries, then plaintext reasoning. An encrypted
        // payload is evidence of reasoning, not text we can decrypt.
        var text = _responsesReasoningText(item['summary']);
        if (text.isEmpty) text = _responsesReasoningText(item['content']);
        final encrypted = item['encrypted_content'];
        if (text.isEmpty && encrypted is String && encrypted.isNotEmpty) {
          text =
              '(encrypted reasoning — ${encrypted.length} characters; '
              'not readable)';
        }
        blocks.add(text.isEmpty ? RawBlock(item) : ThinkingBlock(text));
      } else if (t == 'function_call' || t == 'tool_call') {
        Object? input;
        final args = item['arguments'];
        if (args is String) {
          try {
            input = jsonDecode(args);
          } catch (_) {
            input = args;
          }
        } else if (args is Map) {
          input = args;
        }
        blocks.add(
          ToolUseBlock(
            id: (asString(item['id'])) ?? (asString(item['call_id'])) ?? '',
            name: (asString(item['name'])) ?? 'tool_use',
            input: input,
          ),
        );
      } else {
        blocks.add(RawBlock(item));
      }
    }
  }
  return ParsedResponse(
    format: 'responses',
    message: ParsedMessage(
      role: 'assistant',
      content: blocks,
      status: asString(body['status']),
      usage: _normaliseUsage(body['usage']),
    ),
    usage: _normaliseUsage(body['usage']),
  );
}

String _responsesReasoningText(Object? parts) {
  if (parts is! List) return '';
  return parts
      .whereType<Map>()
      .map((part) => part['text'])
      .whereType<String>()
      .where((text) => text.isNotEmpty)
      .join('\n');
}

ParsedResponse? _normaliseAnthropicResponse(Map<String, dynamic> body) {
  final content = body['content'];
  final blocks = content is List ? content : const [];
  return ParsedResponse(
    format: 'anthropic',
    message: ParsedMessage(
      role: 'assistant',
      content: blocks,
      stopReason: asString(body['stop_reason']),
      usage: _normaliseUsage(body['usage']),
    ),
    usage: _normaliseUsage(body['usage']),
  );
}

ParsedResponse? _normaliseGeminiResponse(Map<String, dynamic> body) {
  final blocks = <ParsedContentBlock>[];
  final candidates = body['candidates'];
  String? finishReason;
  if (candidates is List) {
    for (final candidate in candidates) {
      if (candidate is! Map) continue;
      final c = candidate['content'];
      if (c is! Map) continue;
      final parts = c['parts'];
      if (parts is! List) continue;
      for (final part in parts) {
        if (part is! Map) continue;
        if (part['text'] is String && (part['text'] as String).isNotEmpty) {
          if (part['thought'] == true) {
            blocks.add(ThinkingBlock(part['text'] as String));
          } else {
            blocks.add(TextBlock(part['text'] as String));
          }
        }
        final fc = part['functionCall'];
        if (fc is Map) {
          final args = fc['args'];
          blocks.add(
            ToolUseBlock(
              id: (asString(fc['id'])) ?? '',
              name: (asString(fc['name'])) ?? 'tool_use',
              input: args is Map ? args : <String, dynamic>{},
            ),
          );
        }
      }
      finishReason ??= asString(candidate['finishReason']);
    }
  }
  return ParsedResponse(
    format: 'gemini',
    message: ParsedMessage(
      role: 'assistant',
      content: blocks,
      finishReason: finishReason,
      usage: _normaliseUsage(body['usageMetadata']),
    ),
    usage: _normaliseUsage(body['usageMetadata']),
  );
}

ParsedUsage? _normaliseUsage(Object? u) {
  return normaliseUsage(u);
}

/// Public for testing — wraps [_normaliseUsage].
ParsedUsage? normaliseUsage(Object? u) {
  if (u is! Map) return null;
  // Coerce rather than cast: gateways do emit token counts as JSON floats, and
  // `as int?` throws on a double. The daemon's `asInt64` truncates instead.
  final input = asInt(
    u['input_tokens'] ?? u['prompt_tokens'] ?? u['promptTokenCount'],
  );
  final output = asInt(
    u['output_tokens'] ?? u['completion_tokens'] ?? u['candidatesTokenCount'],
  );
  final responsesDetails = u['input_tokens_details'];
  final chatDetails = u['prompt_tokens_details'];
  final cached = asInt(
    u['cache_read_input_tokens'] ??
        u['cached_tokens'] ??
        u['cachedContentTokenCount'] ??
        (responsesDetails is Map ? responsesDetails['cached_tokens'] : null) ??
        (chatDetails is Map ? chatDetails['cached_tokens'] : null),
  );
  if (input == null && output == null && cached == null) return null;
  // Only the raw Responses nested shape includes cache reads in its input
  // total. Canonical daemon usage already reports fresh input separately.
  final rawCached = responsesDetails is Map
      ? asInt(responsesDetails['cached_tokens'])
      : null;
  final subtractCache =
      u['cache_read_input_tokens'] == null &&
      u['input_tokens'] != null &&
      rawCached != null &&
      rawCached >= 0 &&
      rawCached <= input!;
  return ParsedUsage(
    inputTokens: subtractCache ? input - rawCached : input,
    outputTokens: output,
    cacheReadInputTokens: cached,
  );
}

// ============================================================================
// Tool extraction
// ============================================================================

/// Pull the available-tool definitions out of a request body, normalised
/// into a common {name, description, schema, raw} shape regardless of
/// which of the four supported formats the client spoke. Returns an
/// empty list when the body has no tools array or the format is
/// unknown. The returned order matches the wire order so the inspector
/// can render the tools section in the same position the operator
/// would see them in the raw body.
List<ParsedTool> extractTools(Map<String, dynamic>? body, String format) {
  final out = <ParsedTool>[];
  if (body == null) return out;
  final tools = body['tools'];
  if (tools is! List) return out;
  if (format == 'anthropic') {
    for (final t in tools) {
      if (t is! Map) continue;
      final schema = t['input_schema'];
      out.add(
        ParsedTool(
          name: (asString(t['name'])) ?? (asString(t['type'])) ?? '',
          description: t['description'] is String
              ? t['description'] as String
              : '',
          schema: schema is Map ? schema : <String, dynamic>{},
          raw: t,
        ),
      );
    }
  } else if (format == 'chat_completions' || format == 'responses') {
    for (final t in tools) {
      if (t is! Map) continue;
      // OpenAI Chat: {type:'function', function:{...}}. Some clients
      // emit the bare function shape {name, description, parameters}.
      final fn = t['function'] is Map ? t['function'] as Map : t;
      final params = fn['parameters'] ?? fn['input_schema'];
      out.add(
        ParsedTool(
          name:
              ((asString(fn['name'])) ??
              (asString(fn['type'])) ??
              (asString(t['name'])) ??
              (asString(t['type'])) ??
              ''),
          description: (asString(fn['description'])) ?? '',
          schema: params is Map ? params : <String, dynamic>{},
          raw: t,
        ),
      );
    }
  } else if (format == 'gemini') {
    for (final tool in tools) {
      if (tool is! Map) continue;
      final decls =
          tool['function_declarations'] ?? tool['functionDeclarations'];
      if (decls is List) {
        for (final d in decls) {
          if (d is! Map) continue;
          final params = d['parameters'];
          out.add(
            ParsedTool(
              name: (asString(d['name'])) ?? '',
              description: (asString(d['description'])) ?? '',
              schema: params is Map ? params : <String, dynamic>{},
              raw: d,
            ),
          );
        }
      } else {
        out.add(
          ParsedTool(
            name: ((asString(tool['name'])) ?? (asString(tool['type'])) ?? ''),
            description: '',
            schema: <String, dynamic>{},
            raw: tool,
          ),
        );
      }
    }
  }
  return out;
}

// ============================================================================
// Content-block normaliser
// ============================================================================

/// Convert a message content field (string, array of parts, or single
/// object) into a uniform list of content blocks the renderer can
/// dispatch on. Pure function — no widget tree access.
List<ParsedContentBlock> normaliseContentBlocks(Object? content) {
  if (content == null) return const [];
  if (content is ParsedContentBlock) return [content];
  if (content is String) {
    if (content.isEmpty) return const [];
    final wrapped = _detectInjectedWrapper(TextBlock(content));
    return [wrapped];
  }
  if (content is List) {
    final out = <ParsedContentBlock>[];
    for (final p in content) {
      if (p == null) continue;
      if (p is ParsedContentBlock) {
        out.add(p is TextBlock ? _detectInjectedWrapper(p) : p);
        continue;
      }
      if (p is String) {
        if (p.isNotEmpty) out.add(_detectInjectedWrapper(TextBlock(p)));
        continue;
      }
      if (p is! Map) continue;
      // Thinking variants: o1/o3/DeepSeek-R1 + Anthropic extended thinking
      if (p['type'] == 'thinking' ||
          p['type'] == 'thinking_delta' ||
          p['thinking'] != null) {
        out.add(
          ThinkingBlock(
            (asString(p['thinking'])) ?? (asString(p['text'])) ?? '',
          ),
        );
      } else if (p['type'] == 'tool_use' ||
          p['functionCall'] != null ||
          p['tool_call'] != null ||
          p['type'] == 'function_call') {
        final fn = p['functionCall'] is Map ? p['functionCall'] as Map : p;
        out.add(
          ToolUseBlock(
            id: (asString(p['id'])) ?? '',
            name:
                ((asString(fn['name'])) ??
                (asString(fn['function'])) ??
                'tool_use'),
            input:
                fn['args'] ??
                fn['input'] ??
                fn['arguments'] ??
                <String, dynamic>{},
          ),
        );
      } else if (p['type'] == 'tool_result') {
        // Anthropic tool_result block. Content can be a string or an
        // array of structured blocks. cache_control is dropped because
        // it's a prompt-cache marker, not content.
        out.add(
          ToolResultBlock(
            toolUseId: (asString(p['tool_use_id'])) ?? '',
            isError: p['is_error'] == true,
            content: p['content'],
          ),
        );
      } else if (looksLikeImagePart(p)) {
        out.add(ImageBlock(resolveImageReference(p)));
      } else if (p['type'] == 'text' || p['text'] != null) {
        out.add(_detectInjectedWrapper(TextBlock((asString(p['text'])) ?? '')));
      } else {
        out.add(RawBlock(p));
      }
    }
    return out;
  }
  // Single object — treat as one block in its declared shape.
  if (content is Map &&
      (content['type'] == 'text' || content['text'] != null)) {
    return [
      _detectInjectedWrapper(TextBlock((asString(content['text'])) ?? '')),
    ];
  }
  return [RawBlock(content)];
}

/// Convert an OpenAI Chat `tool_calls` array
/// (`[{id, type, function: {name, arguments}}]`) into the same
/// [ToolUseBlock]s the content normaliser emits, so the renderer can
/// dispatch them through the existing tool_use branch.
///
/// `arguments` is an encoded JSON string; it is parsed when possible and
/// kept as the raw string when malformed, because operators need to see
/// what is actually on the wire rather than a silently rewrapped payload.
/// Returns [] for a missing or non-list input. Mirrors the daemon web UI's
/// `normaliseToolCalls`.
List<ParsedContentBlock> normaliseToolCalls(Object? toolCalls) {
  if (toolCalls is! List) return const [];
  final out = <ParsedContentBlock>[];
  for (final tc in toolCalls) {
    if (tc is! Map) continue;
    final fn = tc['function'] is Map ? tc['function'] as Map : const {};
    Object? input = <String, dynamic>{};
    final args = fn['arguments'];
    if (args is String) {
      if (args.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(args);
          input = decoded is Map ? _asStringMap(decoded) : decoded;
        } catch (_) {
          input = args;
        }
      }
    } else if (args != null) {
      input = args;
    }
    out.add(
      ToolUseBlock(
        id: (asString(tc['id'])) ?? (asString(tc['tool_call_id'])) ?? '',
        name: (asString(fn['name'])) ?? (asString(tc['name'])) ?? 'tool_call',
        input: input,
      ),
    );
  }
  return out;
}

// ============================================================================
// Image reference resolution
// ============================================================================

/// Normalize any provider's image part into a single renderable reference.
///
/// Every provider spells inline images differently, and only two of them put a
/// plain string where the inspector historically expected one:
///
/// * OpenAI chat — `{type: 'image_url', image_url: {url: 'data:…'}}`
/// * OpenAI Responses — `{type: 'input_image', image_url: 'data:…'}`
/// * Anthropic — `{type: 'image', source: {type: 'base64', media_type, data}}`
/// * Gemini — `{inlineData: {mimeType, data}}`
/// * Ollama — `{images: ['…']}`
///
/// Anthropic and Gemini carry raw base64 rather than a `data:` URI, so the URI
/// is rebuilt from the declared media type. Anything that cannot be resolved
/// yields null and renders as a placeholder instead of throwing: a capture is
/// often truncated mid-payload, and dropping one image should not blank the
/// whole inspect modal.
String? resolveImageReference(Map part) {
  // OpenAI chat completions: image_url is an object holding the url.
  final imageUrl = part['image_url'];
  if (imageUrl is Map) {
    final url = imageUrl['url'];
    if (url is String && url.isNotEmpty) return url;
  } else if (imageUrl is String && imageUrl.isNotEmpty) {
    // OpenAI Responses API: image_url is the reference itself.
    return imageUrl;
  }

  // Anthropic: source discriminated by `type`.
  final source = part['source'];
  if (source is Map) {
    if (source['type'] == 'url') {
      final url = source['url'];
      if (url is String && url.isNotEmpty) return url;
    }
    final data = source['data'];
    if (data is String && data.isNotEmpty) {
      final mediaType =
          (asString(source['media_type'])) ?? (asString(source['type']));
      return _buildDataUri(mediaType, data);
    }
  }

  // Gemini: inlineData / inline_data.
  for (final key in const ['inlineData', 'inline_data']) {
    final inline = part[key];
    if (inline is Map) {
      final data = inline['data'];
      if (data is String && data.isNotEmpty) {
        return _buildDataUri(asString(inline['mimeType']), data);
      }
    }
  }

  // Ollama chat: bare base64 strings, no media type declared.
  final images = part['images'];
  if (images is List && images.isNotEmpty && images.first is String) {
    final data = images.first as String;
    if (data.isNotEmpty) return _buildDataUri(null, data);
  }

  for (final key in const ['url', 'source_url']) {
    final value = part[key];
    if (value is String && value.isNotEmpty) return value;
  }
  return null;
}

/// Whether a content part should render as an image.
///
/// Declared image types are trusted outright. Without one, the part has to look
/// like an image without resembling anything else: Anthropic `document` and
/// `audio` parts carry the same `source: {type: 'base64', …}` shape, and
/// misreading them as images would show "cannot decode" where a document block
/// belongs.
bool looksLikeImagePart(Map part) {
  switch (part['type']) {
    case 'image':
    case 'input_image':
    case 'image_url':
      return true;
    case 'document':
    case 'audio':
    case 'audio_url':
    case 'text':
    case 'input_text':
    case 'output_text':
    case 'file':
      return false;
  }
  return part['source'] is Map ||
      part['inlineData'] != null ||
      part['inline_data'] != null ||
      part['images'] is List;
}

String _buildDataUri(String? mediaType, String data) {
  // Already a URI: pass through untouched so a `data:` with parameters
  // (charset, base64 variants) survives byte-for-byte.
  if (data.startsWith('data:')) return data;
  final mime = (mediaType == null || mediaType.isEmpty)
      ? 'image/png'
      : mediaType;
  return 'data:$mime;base64,$data';
}

// ============================================================================
// Injected wrapper detection (Claude Code-style XML wrappers)
// ============================================================================

const Map<String, String> _knownInjectedTags = {
  'system-reminder': 'System reminder',
  'local-command-caveat': 'Local command caveat',
  'command-name': 'Command name',
  'command-message': 'Command message',
  'command-args': 'Command args',
  'local-command-stdout': 'Local command stdout',
  'user-message-subcontent': 'User message subcontent',
  'environment_context': 'Environment context',
};

final RegExp _injectedRe = RegExp(r'^\s*<([a-zA-Z][\w-]*)>([\s\S]*)<\/\1>\s*$');

/// Detect text blocks wrapped in Claude Code-style injected XML tags
/// (e.g. `<system-reminder>`, `<local-command-caveat>`). Anything else
/// passes through unchanged.
ParsedContentBlock _detectInjectedWrapper(TextBlock block) {
  final m = _injectedRe.firstMatch(block.text);
  if (m == null) return block;
  final tag = (m.group(1) ?? '').toLowerCase();
  final label = _knownInjectedTags[tag];
  if (label == null) return block;
  return SystemReminderBlock(tag: tag, label: label, text: m.group(2) ?? '');
}

// ============================================================================
// SSE re-assembly (streaming responses)
// ============================================================================

/// SSE reassembler — feeds in raw `text/event-stream` bytes and pulls
/// out a reconstructed response the parsed view can render.
///
/// Mirrors the JS port in `internal/api/web/sse-reassembler.js`.
class SseReassembler {
  String _buf = '';
  String? _currentEvent;
  final List<String> _currentData = [];
  Map<String, dynamic>? _snapshot;
  String? _format;
  bool _complete = false;

  /// Whether a protocol terminal marker was received, not whether the
  /// reconstructed snapshot contains renderable content.
  bool get complete => _complete;

  // OpenAI Responses: accumulate output items by output_index so deltas
  // don't clobber the slot.
  final List<Map<String, dynamic>> _responsesOutput = [];

  /// Feed a chunk of SSE bytes. Multiple chunks can be fed; partial
  /// frames are buffered until a blank line is seen.
  void feed(String chunk) {
    _buf += chunk;
    var start = 0;
    var nl = _buf.indexOf('\n', start);
    while (nl != -1) {
      final line = _buf.substring(start, nl);
      _feedLine(
        line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
      );
      start = nl + 1;
      nl = _buf.indexOf('\n', start);
    }
    // Retain only the unfinished line once, not the entire remaining payload
    // after every line (quadratic copying for large captured SSE responses).
    if (start > 0) _buf = _buf.substring(start);
  }

  void _feedLine(String line) {
    if (line.startsWith('event:')) {
      _currentEvent = line.substring(6).trim();
      _currentData.clear();
      return;
    }
    if (line.startsWith('data:')) {
      var rest = line.substring(5);
      if (rest.startsWith(' ')) rest = rest.substring(1);
      _currentData.add(rest);
      return;
    }
    if (line.isEmpty) {
      if (_currentEvent != null || _currentData.isNotEmpty) _emitEvent();
    }
  }

  void _emitEvent() {
    final raw = _currentData.join('\n');
    // OpenAI Chat Completions terminator.
    if (raw == '[DONE]' && _currentEvent == null) {
      _complete = true;
      _format ??= 'chat_completions';
      _currentEvent = null;
      _currentData.clear();
      return;
    }
    Object? data;
    try {
      data = jsonDecode(raw);
    } catch (_) {
      data = raw;
    }
    final eventType =
        _currentEvent ??
        (data is Map && data['type'] is String
            ? data['type'] as String
            : 'message');
    if (data is Map) _accumulate(eventType, _asStringMap(data));
    _currentEvent = null;
    _currentData.clear();
  }

  void _accumulate(String eventType, Map<String, dynamic> data) {
    _format ??= _detectFormat(eventType, data);
    if ((_format == 'anthropic' && eventType == 'message_stop') ||
        (_format == 'responses' &&
            const {
              'response.completed',
              'response.done',
              'response.incomplete',
              'response.failed',
            }.contains(eventType))) {
      _complete = true;
    }
    if (_format == 'gemini') {
      final candidates = data['candidates'];
      if (data['usageMetadata'] is Map ||
          (candidates is List &&
              candidates.whereType<Map>().any((candidate) {
                final reason = candidate['finishReason'];
                return reason is String && reason.isNotEmpty;
              }))) {
        _complete = true;
      }
    }
    switch (_format) {
      case 'chat_completions':
        _accumulateChat(data);
        break;
      case 'responses':
        _accumulateResponses(eventType, data);
        break;
      case 'anthropic':
        _accumulateAnthropic(eventType, data);
        break;
      case 'gemini':
        _accumulateGemini(data);
        break;
    }
  }

  String? _detectFormat(String eventType, Map<String, dynamic> data) {
    if (const {
      'message_start',
      'content_block_start',
      'content_block_delta',
      'content_block_stop',
      'message_delta',
      'message_stop',
    }.contains(eventType)) {
      return 'anthropic';
    }
    if (const {
      'response.created',
      'response.in_progress',
      'response.output_item.added',
      'response.output_item.done',
      'response.output_text.delta',
      'response.completed',
      'response.incomplete',
      'response.failed',
      'response.error',
      'response.done',
    }.contains(eventType)) {
      return 'responses';
    }
    if (data['choices'] is List &&
        (data['choices'] as List).isNotEmpty &&
        (data['choices'] as List).first is Map &&
        ((data['choices'] as List).first as Map)['delta'] != null) {
      return 'chat_completions';
    }
    if (data['candidates'] != null || data['usageMetadata'] != null) {
      return 'gemini';
    }
    return null;
  }

  // ---- Chat Completions ----
  void _accumulateChat(Map<String, dynamic> data) {
    final choices = data['choices'] as List? ?? const [];
    final usage = data['usage'];
    if (choices.isEmpty) {
      if (usage is Map && _snapshot != null) _mergeUsage(usage);
      return;
    }
    final choice = choices.first;
    if (choice is! Map) return;
    final delta = choice['delta'];
    if (delta is! Map) return;
    final finishReason = choice['finish_reason'];

    _snapshot ??= {
      'id': data['id'] ?? '',
      'object': 'chat.completion',
      'model': data['model'] ?? '',
      'choices': [
        {
          'index': 0,
          'message': {'role': delta['role'] ?? 'assistant', 'content': ''},
          'finish_reason': null,
        },
      ],
      'content': <Map<String, dynamic>>[],
    };
    final choicesList = _snapshot!['choices'] as List;
    final firstChoice = choicesList.first as Map;
    final msg = firstChoice['message'] as Map;
    final blocks = _snapshot!['content'] as List<Map<String, dynamic>>;

    final role = delta['role'];
    if (role is String && role.isNotEmpty) msg['role'] = role;
    final content = delta['content'];
    if (content is String && content.isNotEmpty) {
      msg['content'] = (msg['content'] ?? '') + content;
      _appendTextBlock(blocks, content);
    }
    // Reasoning: o1/o3 / DeepSeek-R1 style `reasoning_content`.
    for (final key in const ['reasoning_content', 'reasoning']) {
      final v = delta[key];
      if (v is String && v.isNotEmpty) {
        msg[key] = (msg[key] ?? '') + v;
        _appendThinkingBlock(blocks, v);
      }
    }
    final toolCalls = delta['tool_calls'];
    if (toolCalls is List) {
      for (final tcDelta in toolCalls) {
        if (tcDelta is! Map) continue;
        final idx = (asInt(tcDelta['index'])) ?? 0;
        msg['tool_calls'] ??= [];
        final tcList = msg['tool_calls'] as List;
        while (tcList.length <= idx) {
          tcList.add({
            'id': '',
            'type': 'function',
            'function': {'name': '', 'arguments': ''},
          });
        }
        final tc = tcList[idx] as Map;
        final id = tcDelta['id'];
        if (id is String) tc['id'] = id;
        final type = tcDelta['type'];
        if (type is String) tc['type'] = type;
        final fnDelta = tcDelta['function'];
        if (fnDelta is Map) {
          final tcFn = tc['function'] as Map;
          final name = fnDelta['name'];
          if (name is String && name.isNotEmpty) {
            tcFn['name'] = (tcFn['name'] ?? '') + name;
          }
          final args = fnDelta['arguments'];
          if (args is String && args.isNotEmpty) {
            tcFn['arguments'] = (tcFn['arguments'] ?? '') + args;
          }
        }
      }
    }
    if (finishReason != null) firstChoice['finish_reason'] = finishReason;
    if (usage is Map) _mergeUsage(usage);
  }

  void _appendTextBlock(List<Map<String, dynamic>> blocks, String text) {
    final last = blocks.isNotEmpty ? blocks.last : null;
    if (last != null && last['type'] == 'text') {
      last['text'] = (last['text'] ?? '') + text;
    } else {
      blocks.add({'type': 'text', 'text': text});
    }
  }

  void _appendThinkingBlock(List<Map<String, dynamic>> blocks, String text) {
    final last = blocks.isNotEmpty ? blocks.last : null;
    if (last != null && last['type'] == 'thinking') {
      last['thinking'] = (last['thinking'] ?? '') + text;
    } else {
      blocks.insert(0, {'type': 'thinking', 'thinking': text});
    }
  }

  void _mergeUsage(Map usage) {
    final norm = _normaliseUsage(usage);
    if (norm == null) return;
    _snapshot!['usage'] = {
      ...(_snapshot!['usage'] as Map? ?? const {}),
      ...norm.toJson(),
    };
  }

  // ---- OpenAI Responses ----
  void _accumulateResponses(String eventType, Map<String, dynamic> data) {
    if (eventType == 'response.created' ||
        eventType == 'response.in_progress') {
      final response = data['response'];
      if (response is Map) {
        _snapshot = _deepCopyMap(response);
        _responsesOutput.clear();
      }
      return;
    }
    if (eventType == 'response.output_item.added' ||
        eventType == 'response.output_item.done') {
      final item = data['item'];
      if (item is! Map) return;
      _snapshot ??= {'object': 'response', 'output': []};
      final idx = (asInt(data['output_index'])) ?? _responsesOutput.length;
      while (_responsesOutput.length <= idx) {
        _responsesOutput.add({});
      }
      _responsesOutput[idx] = _deepCopyMap(item);
      return;
    }
    if (eventType == 'response.output_text.delta') {
      final delta = data['delta'];
      if (delta is! String || delta.isEmpty) return;
      final idx =
          (asInt(data['output_index'])) ?? (_responsesOutput.length - 1);
      if (idx < 0 || idx >= _responsesOutput.length) return;
      final item = _responsesOutput[idx];
      var content = item['content'];
      content ??= [];
      if (content is! List) return;
      Map? part;
      for (final c in content) {
        if (c is Map && c['type'] == 'output_text') {
          part = c;
          break;
        }
      }
      part ??= {'type': 'output_text', 'text': ''};
      if (!content.contains(part)) content.add(part);
      part['text'] = (part['text'] ?? '') + delta;
      item['content'] = content;
      return;
    }
    if (eventType == 'response.completed' ||
        eventType == 'response.done' ||
        eventType == 'response.incomplete' ||
        eventType == 'response.failed') {
      final response = data['response'];
      if (response is Map) {
        final merged = _deepCopyMap(response);
        final previousUsage = _snapshot?['usage'];
        final incomingUsage = merged['usage'];
        if (previousUsage is Map) {
          final usage = {..._asStringMap(previousUsage)};
          if (incomingUsage is Map) {
            for (final entry in incomingUsage.entries) {
              final previous = usage[entry.key];
              usage[entry.key
                  .toString()] = previous is Map && entry.value is Map
                  ? {...previous, ...entry.value as Map}
                  : entry.value;
            }
          }
          merged['usage'] = usage;
        }
        final out = merged['output'];
        if ((out is! List || out.isEmpty) && _responsesOutput.isNotEmpty) {
          merged['output'] = _responsesOutput;
        }
        _snapshot = merged;
      } else {
        _snapshot = _deepCopyMap(data);
      }
      return;
    }
    if (eventType == 'response.error') {
      _snapshot ??= {'output': []};
      final error = <String, dynamic>{};
      for (final k in const ['code', 'message', 'param']) {
        if (data[k] != null) error[k] = data[k];
      }
      _snapshot!['error'] = error.isNotEmpty ? error : _deepCopy(data);
      if (!const [
        'queued',
        'in_progress',
        null,
        '',
        '',
      ].contains(_snapshot!['status'])) {
        // leave status alone when known
      } else {
        _snapshot!['status'] = 'failed';
      }
      return;
    }
  }

  // ---- Anthropic ----
  void _accumulateAnthropic(String eventType, Map<String, dynamic> data) {
    if (eventType == 'message_start') {
      final message = data['message'];
      if (message is Map) _snapshot = _deepCopyMap(message);
      return;
    }
    if (eventType == 'content_block_start') {
      _snapshot ??= {'content': <Map<String, dynamic>>[]};
      var content = _snapshot!['content'];
      if (content is! List) {
        content = <Map<String, dynamic>>[];
        _snapshot!['content'] = content;
      }
      final contentList = content;
      final idx = (asInt(data['index'])) ?? contentList.length;
      final block = data['content_block'] is Map
          ? _deepCopyMap(data['content_block'] as Map)
          : <String, dynamic>{};
      while (contentList.length <= idx) {
        contentList.add(<String, dynamic>{});
      }
      contentList[idx] = block;
      return;
    }
    if (eventType == 'content_block_delta') {
      if (_snapshot == null) return;
      var content = _snapshot!['content'];
      if (content is! List) {
        content = <Map<String, dynamic>>[];
        _snapshot!['content'] = content;
      }
      final contentList = content;
      final idx = (asInt(data['index'])) ?? 0;
      final delta = data['delta'];
      if (delta is! Map) return;
      while (contentList.length <= idx) {
        contentList.add(<String, dynamic>{});
      }
      final block = contentList[idx];
      if (block is! Map) return;
      if (delta['type'] == 'text_delta' && delta['text'] is String) {
        block['text'] = (block['text'] ?? '') + delta['text'];
        block['type'] = block['type'] ?? 'text';
      } else if (delta['type'] == 'thinking_delta' &&
          delta['thinking'] is String) {
        block['thinking'] = (block['thinking'] ?? '') + delta['thinking'];
        block['type'] = block['type'] ?? 'thinking';
      } else if (delta['type'] == 'input_json_delta' &&
          delta['partial_json'] is String) {
        block['_partial_json'] =
            (block['_partial_json'] ?? '') + delta['partial_json'];
        block['type'] = block['type'] ?? 'tool_use';
      } else if (delta['type'] == 'signature_delta' &&
          delta['signature'] is String) {
        block['signature'] = (block['signature'] ?? '') + delta['signature'];
      }
      return;
    }
    if (eventType == 'content_block_stop') {
      if (_snapshot == null) return;
      final content = _snapshot!['content'];
      if (content is! List) return;
      final idx = (asInt(data['index'])) ?? 0;
      if (idx < 0 || idx >= content.length) return;
      final block = content[idx];
      if (block is Map && block['_partial_json'] is String) {
        try {
          block['input'] = jsonDecode(block['_partial_json']);
        } catch (_) {
          /* keep partial */
        }
        block.remove('_partial_json');
      }
      return;
    }
    if (eventType == 'message_delta') {
      if (_snapshot == null) return;
      final delta = data['delta'];
      if (delta is Map) {
        for (final entry in delta.entries) {
          _snapshot![entry.key] = entry.value;
        }
      }
      final usage = data['usage'];
      if (usage is Map) {
        _snapshot!['usage'] ??= <String, dynamic>{};
        final snap = _snapshot!['usage'] as Map;
        final norm = _normaliseUsage(usage);
        if (norm != null) {
          for (final entry in norm.toJson().entries) {
            // Missing counts are omitted by toJson; explicit zeros are real.
            snap[entry.key] = entry.value;
          }
        }
      }
      return;
    }
  }

  // ---- Gemini ----
  void _accumulateGemini(Map<String, dynamic> data) {
    if (_snapshot == null || _snapshot!['candidates'] is! List) {
      _snapshot = {'candidates': []};
    }
    for (final entry in data.entries) {
      if (entry.key == 'candidates' || entry.key == 'usageMetadata') continue;
      _snapshot![entry.key] = _deepCopy(entry.value);
    }
    final candidates = data['candidates'];
    if (candidates is List) {
      for (var pos = 0; pos < candidates.length; pos++) {
        final c = candidates[pos];
        if (c is Map) _mergeGeminiCandidate(pos, _asStringMap(c));
      }
    }
    final usageMeta = data['usageMetadata'];
    if (usageMeta is Map) {
      _snapshot!['usageMetadata'] = {
        ...(_snapshot!['usageMetadata'] as Map? ?? const {}),
        ..._deepCopyMap(usageMeta),
      };
      _mergeUsage(usageMeta);
    }
  }

  void _mergeGeminiCandidate(int position, Map<String, dynamic> candidate) {
    final candidates = _snapshot!['candidates'] as List;
    final idx = (asInt(candidate['index'])) ?? position;
    while (candidates.length <= idx) {
      candidates.add(<String, dynamic>{});
    }
    final tgt = candidates[idx] as Map;
    for (final entry in candidate.entries) {
      if (entry.key == 'content' && entry.value is Map) {
        _mergeGeminiCandidateContent(tgt, entry.value as Map);
      } else {
        tgt[entry.key] = _deepCopy(entry.value);
      }
    }
  }

  void _mergeGeminiCandidateContent(Map tgt, Map incoming) {
    var content = tgt['content'];
    if (content is! Map) content = <String, dynamic>{};
    tgt['content'] = content;
    for (final entry in incoming.entries) {
      if (entry.key == 'parts') continue;
      content[entry.key] = _deepCopy(entry.value);
    }
    var parts = content['parts'];
    if (parts is! List) parts = <dynamic>[];
    content['parts'] = parts;
    final incParts = incoming['parts'];
    if (incParts is List) {
      for (final part in incParts) {
        if (part is Map) _appendGeminiPart(parts, part);
      }
    }
  }

  void _appendGeminiPart(List parts, Map part) {
    final keys = part.keys.cast<String>().toSet();
    final isPlainText =
        part['text'] is String &&
        keys.every((k) => k == 'text' || k == 'thought');
    if (isPlainText) {
      final last = parts.isNotEmpty ? parts.last : null;
      if (last is Map &&
          last['text'] is String &&
          last.keys.cast<String>().every(
            (k) => k == 'text' || k == 'thought',
          ) &&
          (last['thought'] == true) == (part['thought'] == true)) {
        last['text'] = (last['text'] ?? '') + part['text'];
        return;
      }
    }
    parts.add(_deepCopy(part));
  }

  /// Pull the reconstructed snapshot out, deep-copied.
  Map<String, dynamic>? reconstruct() {
    if (_snapshot == null) return null;
    final v = _deepCopy(_snapshot!);
    // Output-item events can be readable before a terminal response arrives.
    if (_format == 'responses' && _responsesOutput.isNotEmpty && v is Map) {
      final output = v['output'];
      if (output is! List || output.isEmpty) {
        v['output'] = _deepCopy(_responsesOutput);
      }
    }
    if (v is Map<String, dynamic>) return v;
    return _asStringMap(v as Map);
  }

  /// The format that was detected, if any.
  String? get detectedFormat => _format;

  static Object? _deepCopy(Object v) {
    return _rekey(jsonDecode(jsonEncode(v)));
  }

  /// Like [_deepCopy] but the result is cast to `Map<String, dynamic>`.
  /// Use when the caller knows the JSON value is an object — the cast
  /// would fail at runtime otherwise.
  static Map<String, dynamic> _deepCopyMap(Object v) {
    final result = _rekey(jsonDecode(jsonEncode(v)));
    return result as Map<String, dynamic>;
  }

  /// Re-key nested `Map<dynamic, dynamic>` from jsonDecode into
  /// `Map<String, dynamic>`. Lists are walked recursively; primitives
  /// (including `null`) pass through unchanged.
  static Object? _rekey(Object? v) {
    if (v == null) return null;
    if (v is Map) {
      final out = <String, dynamic>{};
      v.forEach((k, val) {
        out[k.toString()] = _rekey(val);
      });
      return out;
    }
    if (v is List) {
      return v.map((e) => _rekey(e)).toList();
    }
    return v;
  }
}

extension on ParsedUsage {
  Map<String, dynamic> toJson() => {
    if (inputTokens != null) 'input_tokens': inputTokens,
    if (outputTokens != null) 'output_tokens': outputTokens,
    if (cacheReadInputTokens != null)
      'cache_read_input_tokens': cacheReadInputTokens,
  };
}

// ============================================================================
// Top-level parse entry points
// ============================================================================

/// Try to detect the format even before parsing so error messages can
/// hint "unknown format" rather than "JSON parse error". For streaming
/// bodies, the first non-empty data line is enough to identify the
/// four supported protocols.
/// Detect SSE framing without scanning enormous payload lines or relying on
/// upstream Content-Type. Only leading protocol fields count, not strings
/// embedded inside a JSON body.
bool looksLikeSse(String raw) {
  final prefix = raw.substring(0, raw.length.clamp(0, 1024)).trimLeft();
  return prefix.startsWith('event:') ||
      prefix.startsWith('data:') ||
      prefix.startsWith(':') ||
      prefix.startsWith('id:') ||
      prefix.startsWith('retry:');
}

String? previewFormat(String rawBody, String? path, bool isStreaming) {
  String preview = rawBody;
  if (isStreaming) {
    final first = firstSseDataLine(rawBody);
    if (first != null) preview = first;
  }
  Map<String, dynamic>? parsed;
  try {
    parsed = jsonDecode(preview) as Map<String, dynamic>;
  } catch (_) {
    parsed = null;
  }
  return detectFormat(path, parsed);
}

/// Pull the first SSE data line out of an SSE-formatted body.
String? firstSseDataLine(String s) {
  for (final raw in s.split(RegExp(r'\r?\n'))) {
    if (!raw.startsWith('data:')) continue;
    var rest = raw.substring(5);
    if (rest.startsWith(' ')) rest = rest.substring(1);
    if (rest.isNotEmpty && rest != '[DONE]') return rest;
  }
  return null;
}

/// Build a parsed view of a request or response body. For streaming
/// bodies, run it through the SSE reassembler; for non-streaming JSON
/// bodies, normalise once via the format-specific helpers.
class ParsedView {
  final String? format;
  // Request side: list of sections in the canonical LLM order.
  final List<InspectSection>? sections;
  // Response side (or streaming fallback): flat message list.
  final List<ParsedMessage>? messages;
  // Optional usage footer for response-side rendering.
  final ParsedUsage? usage;
  // For SSE, true only after a protocol terminal marker (including failures).
  // Non-streaming bodies use parsing success instead.
  final bool complete;

  const ParsedView({
    this.format,
    this.sections,
    this.messages,
    this.usage,
    this.complete = true,
  });
}

ParsedView buildParsedView({
  required String rawBody,
  required String? path,
  required String kind, // 'request' | 'response'
  required bool isStreaming,
}) {
  // Some upstreams retain application/json on streamed Responses captures.
  // Wire framing is authoritative; do not mistake an SSE body for JSON.
  final streaming = isStreaming || looksLikeSse(rawBody);
  final preview = previewFormat(rawBody, path, streaming);

  if (streaming && kind == 'response') {
    // An SSE stream's event names are authoritative. Its first payload is
    // often only a metadata frame (for example Anthropic's `message_start`),
    // which lacks the normal response-shape fields that [previewFormat]
    // requires and previously caused the inspector to render an empty reply.
    final r = SseReassembler();
    r.feed(rawBody);
    final format = r.detectedFormat ?? preview;
    if (format == null) {
      return const ParsedView(format: null, complete: false);
    }
    final snap = r.reconstruct();
    if (snap != null) {
      final norm = _normaliseResponse(snap, format);
      if (norm != null) {
        return ParsedView(
          format: format,
          messages: [norm.message],
          usage: norm.usage,
          complete: r.complete,
        );
      }
    }
    return ParsedView(format: format, complete: r.complete);
  }

  final format = preview;
  if (format == null) {
    return const ParsedView(format: null, complete: false);
  }

  if (isStreaming) {
    // For requests, snapshots from the reassembler don't apply — fall through
    // to the regular JSON parser below.
  }

  Map<String, dynamic>? parsed;
  try {
    parsed = jsonDecode(rawBody) as Map<String, dynamic>;
  } catch (_) {
    return ParsedView(format: format, complete: false);
  }

  if (kind == 'request') {
    final sections = buildRequestSections(parsed, format, path);
    return ParsedView(format: format, sections: sections, complete: true);
  }

  final resp = _normaliseResponse(parsed, format);
  if (resp == null) {
    return ParsedView(format: format, complete: true);
  }
  return ParsedView(
    format: format,
    messages: [resp.message],
    usage: resp.usage,
    complete: true,
  );
}

/// Walk the top-level keys of a parsed request body, emitting a flat
/// list of sections the inspector can render in place.
///
/// For every format Tresor recognises, the canonical sections are
/// emitted in the LLM's processing order rather than raw JSON key
/// order:
///   - Anthropic Messages:    tools → system → messages
///   - OpenAI Chat Completions: tools → system → messages
///   - OpenAI Responses:      tools → instructions → input[]
///   - Gemini:                systemInstruction → tools → contents
///
/// After the canonical sections are emitted, any remaining top-level
/// keys (operational controls like generationConfig, safetySettings,
/// temperature, etc.) are rendered as JSON below the canonical blocks
/// so the operator still sees them.
List<InspectSection> buildRequestSections(
  Map<String, dynamic> parsed,
  String? format,
  String? path,
) {
  final sections = <InspectSection>[];
  if (format == null) {
    sections.add(JsonSection('body', parsed));
    return sections;
  }

  final req = _normaliseRequest(parsed, format);
  final sysBlocks = req?.system;
  final messages = req?.messages ?? const <ParsedMessage>[];
  final tools = extractTools(parsed, format);

  final messageKey = switch (format) {
    'gemini' => 'contents',
    'responses' => 'input',
    _ => 'messages',
  };

  final systemKey = switch (format) {
    'gemini' =>
      (parsed['system_instruction'] != null
          ? 'system_instruction'
          : (parsed['systemInstruction'] != null ? 'systemInstruction' : null)),
    _ => 'system',
  };

  // Keys we hide from the inspector — they're either redundant with
  // the meta header or are operational controls that don't add value
  // when shown in line with the messages.
  const hidden = <String>{
    'model',
    'id',
    'stream',
    'max_tokens',
    'temperature',
    'top_p',
    'top_k',
    'stop',
    'metadata',
    'output_config',
    'thinking',
    'anthropic_version',
    'metadata_user_id',
    'safety_identifier',
  };

  final emitted = <String>{};

  if (format == 'anthropic' || format == 'chat_completions') {
    if (tools.isNotEmpty) {
      sections.add(ToolsSection(tools));
      emitted.add('tools');
    }
    if (sysBlocks != null && sysBlocks.isNotEmpty) {
      sections.add(SystemSection(sysBlocks));
      if (systemKey != null) emitted.add(systemKey);
    }
    if (messages.isNotEmpty) {
      sections.add(MessagesSection(messages));
      emitted.add(messageKey);
    }
  } else if (format == 'responses') {
    if (tools.isNotEmpty) {
      sections.add(ToolsSection(tools));
      emitted.add('tools');
    }
    if (sysBlocks != null && sysBlocks.isNotEmpty) {
      sections.add(SystemSection(sysBlocks));
      emitted.add('instructions');
    }
    if (messages.isNotEmpty) {
      sections.add(MessagesSection(messages));
      emitted.add(messageKey);
    }
  } else if (format == 'gemini') {
    if (sysBlocks != null && sysBlocks.isNotEmpty && systemKey != null) {
      sections.add(SystemSection(sysBlocks));
      emitted.add(systemKey);
    }
    if (tools.isNotEmpty) {
      sections.add(ToolsSection(tools));
      emitted.add('tools');
    }
    if (messages.isNotEmpty) {
      sections.add(MessagesSection(messages));
      emitted.add(messageKey);
    }
  }

  // Anything left is rendered as JSON below the canonical blocks.
  for (final entry in parsed.entries) {
    final k = entry.key;
    if (hidden.contains(k)) continue;
    if (emitted.contains(k)) continue;
    final v = entry.value;
    if (v == null) continue;
    sections.add(JsonSection(k, v));
  }

  if (sections.isEmpty) {
    sections.add(JsonSection('body', parsed));
  }
  return sections;
}
