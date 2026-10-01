import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/services/inspect_parser.dart';

void main() {
  group('format detection', () {
    test('detects Anthropic from URL path', () {
      expect(detectFormat('/v1/messages', null), 'anthropic');
    });

    test('detects Gemini from /v1beta/ prefix', () {
      expect(
        detectFormat('/v1beta/models/foo:generateContent', null),
        'gemini',
      );
    });

    test('detects chat_completions from body shape', () {
      final body = {'messages': <Map<String, dynamic>>[]};
      expect(detectFormat(null, body), 'chat_completions');
    });

    test('detects responses from input array', () {
      final body = {'input': <Map<String, dynamic>>[]};
      expect(detectFormat(null, body), 'responses');
    });

    test('detects gemini from contents array', () {
      final body = {'contents': <Map<String, dynamic>>[]};
      expect(detectFormat(null, body), 'gemini');
    });

    test(
      'messages alone is chat_completions (system+messages still chat_completions)',
      () {
        // `messages` is checked first, so a body that has both `system`
        // and `messages` is detected as chat_completions — same as the
        // upstream JS. The `system` field on a chat-completions body
        // would be lifted into req.system by the normaliser.
        final body = {'system': 'be helpful', 'messages': []};
        expect(detectFormat(null, body), 'chat_completions');
      },
    );

    test('returns null when nothing matches', () {
      expect(detectFormat(null, {'foo': 'bar'}), isNull);
    });
  });

  group('request parsing', () {
    test('OpenAI Chat Completions: tools → system → messages', () {
      final body = {
        'model': 'gpt-4o',
        'messages': [
          {'role': 'system', 'content': 'You are helpful.'},
          {'role': 'user', 'content': 'Hello'},
          {'role': 'assistant', 'content': 'Hi'},
          {'role': 'user', 'content': 'What is 2+2?'},
        ],
        'tools': [
          {
            'type': 'function',
            'function': {
              'name': 'get_weather',
              'description': 'Get current weather for a city',
              'parameters': {
                'type': 'object',
                'properties': {
                  'city': {'type': 'string'},
                },
              },
            },
          },
        ],
        'temperature': 0.5,
      };

      // `temperature` is in the hidden-key list (operational control
      // that the inspector doesn't re-render in line with messages),
      // so only 3 sections are emitted.
      final sections = buildRequestSections(body, 'chat_completions', null);
      expect(sections.length, 3); // tools, system, messages
      expect(sections[0], isA<ToolsSection>());
      expect(sections[1], isA<SystemSection>());
      expect(sections[2], isA<MessagesSection>());

      final tools = (sections[0] as ToolsSection).tools;
      expect(tools.length, 1);
      expect(tools.first.name, 'get_weather');
      expect(tools.first.description, 'Get current weather for a city');
      expect(tools.first.schema, isA<Map>());

      final sysSection = sections[1] as SystemSection;
      expect(sysSection.content.length, 1);
      expect((sysSection.content.first as TextBlock).text, 'You are helpful.');

      final msgsSection = sections[2] as MessagesSection;
      // System-role message was hoisted out — only 3 messages remain.
      expect(msgsSection.messages.length, 3);
      expect(msgsSection.messages.first.role, 'user');
    });

    test('Anthropic: tools → system → messages', () {
      final body = {
        'model': 'claude-sonnet-4',
        'system': 'You are helpful.',
        'messages': [
          {'role': 'user', 'content': 'Hi'},
        ],
        'tools': [
          {
            'name': 'get_weather',
            'description': 'Get current weather',
            'input_schema': {'type': 'object'},
          },
        ],
      };

      final sections = buildRequestSections(body, 'anthropic', null);
      expect(sections.length, 3);
      expect(sections[0], isA<ToolsSection>());
      expect(sections[1], isA<SystemSection>());
      expect(sections[2], isA<MessagesSection>());
    });

    test('OpenAI Responses: tools → instructions → input[]', () {
      final body = {
        'model': 'gpt-4o',
        'instructions': 'You are helpful.',
        'input': [
          {'type': 'message', 'role': 'user', 'content': 'Hi'},
        ],
        'tools': [
          {
            'type': 'function',
            'function': {
              'name': 'get_weather',
              'parameters': {'type': 'object'},
            },
          },
        ],
      };

      final sections = buildRequestSections(body, 'responses', null);
      expect(sections.length, 3);
      expect(sections[0], isA<ToolsSection>());
      expect(sections[1], isA<SystemSection>());
      expect(sections[2], isA<MessagesSection>());
      // System section was sourced from `instructions` but rendered as
      // 'system' so the renderer can dispatch uniformly.
      expect((sections[1] as SystemSection).content.length, 1);
    });

    test('Gemini: systemInstruction → tools → contents', () {
      final body = {
        'model': 'gemini-1.5-pro',
        'systemInstruction': {
          'parts': [
            {'text': 'You are helpful.'},
          ],
        },
        'contents': [
          {
            'role': 'user',
            'parts': [
              {'text': 'Hi'},
            ],
          },
        ],
        'tools': [
          {
            'function_declarations': [
              {
                'name': 'get_weather',
                'description': 'Get current weather',
                'parameters': {'type': 'object'},
              },
            ],
          },
        ],
      };

      final sections = buildRequestSections(body, 'gemini', null);
      expect(sections.length, 3);
      expect(sections[0], isA<SystemSection>());
      expect(sections[1], isA<ToolsSection>());
      expect(sections[2], isA<MessagesSection>());

      // system_key should be marked as emitted so the fall-through
      // walker doesn't double-print it.
      final messages = (sections[2] as MessagesSection).messages;
      expect(messages.first.role, 'user');
    });

    test('hidden operational keys are not emitted as sections', () {
      final body = {
        'model': 'gpt-4o',
        'messages': [],
        'temperature': 0.7,
        'top_p': 0.9,
        'stream': true,
        'metadata': {'user_id': 'u-1'},
      };
      final sections = buildRequestSections(body, 'chat_completions', null);
      // Hidden keys (model, temperature, top_p, stream, metadata) are
      // dropped. Empty `messages` skips MessagesSection. The remaining
      // `messages` key is then caught by the fall-through walker and
      // emitted as a JSON section (its value is `[]`).
      expect(sections.length, 1);
      expect(sections[0], isA<JsonSection>());
      expect((sections[0] as JsonSection).label, 'messages');
    });

    test('unknown top-level keys are rendered as JSON', () {
      final body = {
        'model': 'gpt-4o',
        'messages': [],
        'custom_thing': {'nested': 'value'},
      };
      final sections = buildRequestSections(body, 'chat_completions', null);
      expect(sections.length, 2);
      expect((sections[1] as JsonSection).label, 'custom_thing');
    });
  });

  group('tool extraction', () {
    test('Anthropic tools: input_schema', () {
      final body = {
        'tools': [
          {
            'name': 'f',
            'description': 'd',
            'input_schema': {'type': 'object'},
          },
        ],
      };
      final tools = extractTools(body, 'anthropic');
      expect(tools.length, 1);
      expect(tools.first.name, 'f');
      expect(tools.first.schema, {'type': 'object'});
    });

    test('OpenAI Chat tools: function.parameters', () {
      final body = {
        'tools': [
          {
            'type': 'function',
            'function': {
              'name': 'f',
              'description': 'd',
              'parameters': {'type': 'object'},
            },
          },
        ],
      };
      final tools = extractTools(body, 'chat_completions');
      expect(tools.length, 1);
      expect(tools.first.name, 'f');
    });

    test('Gemini tools: function_declarations', () {
      final body = {
        'tools': [
          {
            'function_declarations': [
              {'name': 'f1', 'description': 'd1'},
              {'name': 'f2'},
            ],
          },
        ],
      };
      final tools = extractTools(body, 'gemini');
      expect(tools.length, 2);
      expect(tools[0].name, 'f1');
      expect(tools[1].name, 'f2');
    });

    test('unknown format returns empty list', () {
      expect(
        extractTools({
          'tools': [{}],
        }, 'unknown'),
        isEmpty,
      );
    });
  });

  group('content normaliser', () {
    test('bare string becomes a single text block', () {
      final blocks = normaliseContentBlocks('hello');
      expect(blocks.length, 1);
      expect(blocks.first, isA<TextBlock>());
      expect((blocks.first as TextBlock).text, 'hello');
    });

    test('array of {type:text, text} becomes text blocks', () {
      final blocks = normaliseContentBlocks([
        {'type': 'text', 'text': 'a'},
        {'type': 'text', 'text': 'b'},
      ]);
      expect(blocks.length, 2);
      expect((blocks[0] as TextBlock).text, 'a');
      expect((blocks[1] as TextBlock).text, 'b');
    });

    test('tool_use block is normalised', () {
      final blocks = normaliseContentBlocks([
        {
          'type': 'tool_use',
          'id': 't1',
          'name': 'get_weather',
          'input': {'city': 'SF'},
        },
      ]);
      expect(blocks.first, isA<ToolUseBlock>());
      final b = blocks.first as ToolUseBlock;
      expect(b.id, 't1');
      expect(b.name, 'get_weather');
      expect(b.input, {'city': 'SF'});
    });

    test('tool_result block is normalised', () {
      final blocks = normaliseContentBlocks([
        {
          'type': 'tool_result',
          'tool_use_id': 't1',
          'is_error': true,
          'content': 'boom',
        },
      ]);
      expect(blocks.first, isA<ToolResultBlock>());
      final b = blocks.first as ToolResultBlock;
      expect(b.toolUseId, 't1');
      expect(b.isError, true);
      expect(b.content, 'boom');
    });

    test('thinking block is normalised', () {
      final blocks = normaliseContentBlocks([
        {'type': 'thinking', 'thinking': 'deep thought'},
      ]);
      expect(blocks.first, isA<ThinkingBlock>());
      expect((blocks.first as ThinkingBlock).thinking, 'deep thought');
    });

    test('image block is normalised', () {
      final blocks = normaliseContentBlocks([
        {
          'type': 'image_url',
          'image_url': {'url': 'https://x/y.png'},
        },
      ]);
      expect(blocks.first, isA<ImageBlock>());
      expect((blocks.first as ImageBlock).url, 'https://x/y.png');
    });

    test('Claude Code <system-reminder> wrapper is detected', () {
      final blocks = normaliseContentBlocks(
        '<system-reminder>inner text</system-reminder>',
      );
      expect(blocks.length, 1);
      expect(blocks.first, isA<SystemReminderBlock>());
      final b = blocks.first as SystemReminderBlock;
      expect(b.tag, 'system-reminder');
      expect(b.label, 'System reminder');
      expect(b.text, 'inner text');
    });

    test('unknown XML wrapper passes through unchanged', () {
      final blocks = normaliseContentBlocks(
        '<not-a-real-tag>foo</not-a-real-tag>',
      );
      expect(blocks.length, 1);
      expect(blocks.first, isA<TextBlock>());
      expect(
        (blocks.first as TextBlock).text,
        '<not-a-real-tag>foo</not-a-real-tag>',
      );
    });
  });

  group('SSE reassembler', () {
    test(
      'uses Anthropic SSE event detection when preview lacks response shape',
      () {
        const stream = '''
event: message_start
data: {"type":"message_start","message":{"id":"msg_1","role":"assistant","content":[]}}

event: content_block_start
data: {"type":"content_block_start","index":0,"content_block":{"type":"text","text":""}}

event: content_block_delta
data: {"type":"content_block_delta","index":0,"delta":{"type":"text_delta","text":"Rendered reply"}}

event: message_stop
data: {"type":"message_stop"}

''';

        final view = buildParsedView(
          rawBody: stream,
          path: '/v1/chat/completions',
          kind: 'response',
          isStreaming: true,
        );

        expect(view.format, 'anthropic');
        final blocks = normaliseContentBlocks(view.messages!.single.content);
        expect(blocks.single, isA<TextBlock>());
        expect((blocks.single as TextBlock).text, 'Rendered reply');
      },
    );

    test('detects Anthropic format from message_start event', () {
      final r = SseReassembler();
      r.feed(
        'event: message_start\ndata: {"message":{"id":"m_1","role":"assistant","content":[]}}\n\n',
      );
      expect(r.detectedFormat, 'anthropic');
      final snap = r.reconstruct();
      expect(snap, isNotNull);
      expect(snap!['id'], 'm_1');
      expect(snap['role'], 'assistant');
    });

    test('accumulates Anthropic text deltas into one block', () {
      final r = SseReassembler();
      r.feed(
        'event: message_start\ndata: {"message":{"id":"m_1","role":"assistant","content":[],"usage":{"input_tokens":10}}}\n\n',
      );
      r.feed(
        'event: content_block_start\ndata: {"index":0,"content_block":{"type":"text","text":""}}\n\n',
      );
      r.feed(
        'event: content_block_delta\ndata: {"index":0,"delta":{"type":"text_delta","text":"Hello"}}\n\n',
      );
      r.feed(
        'event: content_block_delta\ndata: {"index":0,"delta":{"type":"text_delta","text":" world"}}\n\n',
      );
      r.feed('event: content_block_stop\ndata: {"index":0}\n\n');
      final snap = r.reconstruct();
      expect((snap!['content'] as List).first['text'], 'Hello world');
    });

    test('accumulates Anthropic input_json_delta into a parsed tool input', () {
      final r = SseReassembler();
      r.feed(
        'event: content_block_start\ndata: {"index":0,"content_block":{"type":"tool_use","id":"t_1","name":"get_weather"}}\n\n',
      );
      r.feed(
        'event: content_block_delta\ndata: {"index":0,"delta":{"type":"input_json_delta","partial_json":"{\\"city\\":\\""}}\n\n',
      );
      r.feed(
        'event: content_block_delta\ndata: {"index":0,"delta":{"type":"input_json_delta","partial_json":"SF\\"}"}}\n\n',
      );
      r.feed('event: content_block_stop\ndata: {"index":0}\n\n');
      final snap = r.reconstruct();
      final block = (snap!['content'] as List).first;
      expect(block['name'], 'get_weather');
      expect(block['input'], {'city': 'SF'});
      expect(block.containsKey('_partial_json'), false);
    });

    test('tolerates null-valued JSON fields (Anthropic stop_reason: null)', () {
      // Regression: some Anthropic SSE events ship `null` for fields like
      // `stop_reason` and `stop_sequence` on message_start. _rekey used to
      // cast each map value with `as Object`, which threw on null and
      // crashed the inspect screen with
      // `type 'Null' is not a subtype of type 'Object' in type cast`.
      final r = SseReassembler();
      r.feed(
        'event: message_start\ndata: {"message":{"id":"msg_1","model":"claude","role":"assistant","content":[],"stop_reason":null,"stop_sequence":null,"usage":{"input_tokens":10,"output_tokens":0}}}\n\n',
      );
      r.feed(
        'event: content_block_start\ndata: {"index":0,"content_block":{"type":"text","text":""}}\n\n',
      );
      r.feed(
        'event: content_block_delta\ndata: {"index":0,"delta":{"type":"text_delta","text":"hi"}}\n\n',
      );
      r.feed('event: content_block_stop\ndata: {"index":0}\n\n');
      r.feed('event: message_stop\ndata: {"type":"message_stop"}\n\n');
      final snap = r.reconstruct();
      expect(snap!['content'][0]['text'], 'hi');
      expect(snap['stop_reason'], isNull);
      expect(snap['stop_sequence'], isNull);
    });

    test('accumulates OpenAI Chat Completions deltas', () {
      final r = SseReassembler();
      r.feed(
        'data: {"id":"cmpl-1","model":"gpt-4o","choices":[{"index":0,"delta":{"role":"assistant","content":""},"finish_reason":null}]}\n\n',
      );
      r.feed(
        'data: {"id":"cmpl-1","model":"gpt-4o","choices":[{"index":0,"delta":{"content":"Hello"},"finish_reason":null}]}\n\n',
      );
      r.feed(
        'data: {"id":"cmpl-1","model":"gpt-4o","choices":[{"index":0,"delta":{"content":" there"},"finish_reason":"stop"}],"usage":{"prompt_tokens":5,"completion_tokens":3}}\n\n',
      );
      r.feed('data: [DONE]\n\n');
      final snap = r.reconstruct();
      expect(snap!['choices'][0]['message']['content'], 'Hello there');
      expect(snap['choices'][0]['finish_reason'], 'stop');
      expect(snap['usage']['input_tokens'], 5);
      expect(snap['usage']['output_tokens'], 3);
    });

    test('accumulates OpenAI Responses output items', () {
      final r = SseReassembler();
      r.feed(
        'event: response.created\ndata: {"response":{"id":"resp_1","status":"in_progress","output":[]}}\n\n',
      );
      r.feed(
        'event: response.output_item.added\ndata: {"output_index":0,"item":{"type":"message","role":"assistant","content":[]}}\n\n',
      );
      r.feed(
        'event: response.output_text.delta\ndata: {"output_index":0,"delta":"Hello"}\n\n',
      );
      r.feed(
        'event: response.output_text.delta\ndata: {"output_index":0,"delta":" there"}\n\n',
      );
      r.feed(
        'event: response.completed\ndata: {"response":{"id":"resp_1","status":"completed"}}\n\n',
      );
      final snap = r.reconstruct();
      expect(snap!['status'], 'completed');
      expect((snap['output'][0]['content'][0]['text']), 'Hello there');
    });

    test('accumulates Gemini text and functionCall parts', () {
      final r = SseReassembler();
      r.feed(
        'data: {"candidates":[{"index":0,"content":{"role":"model","parts":[{"text":"Hello"}]}}]}\n\n',
      );
      r.feed(
        'data: {"candidates":[{"index":0,"content":{"role":"model","parts":[{"text":" there"}]}}],"usageMetadata":{"promptTokenCount":3,"candidatesTokenCount":2}}\n\n',
      );
      r.feed(
        'data: {"candidates":[{"index":0,"content":{"role":"model","parts":[{"functionCall":{"name":"get_weather","args":{"city":"SF"}}}]}}]}\n\n',
      );
      final snap = r.reconstruct();
      expect(snap, isNotNull);
      final candidate = (snap!['candidates'] as List).first as Map;
      final parts = candidate['content']['parts'] as List;
      // Two text parts (auto-merged into one by the plain-text detector)
      // followed by the function-call part.
      expect(parts.length, 2);
      expect(parts[0]['text'], 'Hello there');
      expect(parts[1]['functionCall']['name'], 'get_weather');
      expect(parts[1]['functionCall']['args'], {'city': 'SF'});
      // Usage was normalised into the canonical shape and lives on a
      // synthetic `usage` key (Gemini's `usageMetadata` is also kept).
      expect(snap['usage']['input_tokens'], 3);
      expect(snap['usage']['output_tokens'], 2);
    });
  });

  group('usage normalisation', () {
    test('OpenAI prompt/completion tokens map to in/out', () {
      final u = normaliseUsage({'prompt_tokens': 12, 'completion_tokens': 34});
      expect(u, isNotNull);
      expect(u!.inputTokens, 12);
      expect(u.outputTokens, 34);
      expect(u.cacheReadInputTokens, 0);
    });

    test('Anthropic input/output tokens', () {
      final u = normaliseUsage({
        'input_tokens': 7,
        'output_tokens': 11,
        'cache_read_input_tokens': 3,
      });
      expect(u, isNotNull);
      expect(u!.inputTokens, 7);
      expect(u.cacheReadInputTokens, 3);
    });

    test('Gemini promptTokenCount/candidatesTokenCount', () {
      final u = normaliseUsage({
        'promptTokenCount': 9,
        'candidatesTokenCount': 13,
      });
      expect(u, isNotNull);
      expect(u!.inputTokens, 9);
      expect(u.outputTokens, 13);
    });

    test('returns null when neither side is present', () {
      expect(normaliseUsage({'foo': 'bar'}), isNull);
    });
  });

  group('first SSE data line', () {
    test('returns the first non-empty data line', () {
      final first = firstSseDataLine(
        'event: message_start\ndata: {"foo":1}\n\ndata: {"bar":2}\n\n',
      );
      expect(first, '{"foo":1}');
    });

    test('skips [DONE] markers', () {
      final first = firstSseDataLine('data: [DONE]\n\ndata: {"foo":1}\n\n');
      expect(first, '{"foo":1}');
    });

    test('returns null when no data lines exist', () {
      expect(firstSseDataLine('event: ping\n\n'), isNull);
    });
  });
}
