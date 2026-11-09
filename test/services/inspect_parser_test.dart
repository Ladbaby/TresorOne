import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/usage_block.dart';
import 'package:tresor_one/models/usage_stats.dart';
import 'package:tresor_one/services/inspect_parser.dart';

void main() {
  test('Responses wire framing overrides non-streaming headers', () {
    String frame(String type, Map<String, dynamic> fields) =>
        'event: $type\ndata: ${jsonEncode({'type': type, ...fields})}\n\n';
    final tool = {
      'type': 'function_call',
      'id': 'fc_1',
      'call_id': 'call_1',
      'name': 'lookup',
      'arguments': '{"query":"test"}',
    };
    final raw =
        frame('response.created', {
          'response': {
            'object': 'response',
            'status': 'in_progress',
            'output': [],
          },
        }) +
        frame('response.output_item.done', {'output_index': 0, 'item': tool}) +
        frame('response.completed', {
          'response': {
            'object': 'response',
            'status': 'completed',
            'output': [],
          },
        });
    final view = buildParsedView(
      rawBody: raw,
      path: '/v1/responses',
      kind: 'response',
      isStreaming: false,
    );
    expect(view.complete, isTrue);
    expect(view.format, 'responses');
    expect(view.messages, isNotEmpty);
    expect(view.messages!.first.content, isNotEmpty);
    expect(looksLikeSse('{"text":"data: not framing"}'), isFalse);
  });
  group('SSE completion', () {
    String frame(Map<String, dynamic> data, [String? event]) =>
        '${event == null ? '' : 'event: $event\n'}data: ${jsonEncode(data)}\n\n';
    ParsedView parse(String raw, [String? path]) => buildParsedView(
      rawBody: raw,
      path: path,
      kind: 'response',
      isStreaming: true,
    );

    test('Codex data-only Responses frames use payload type', () {
      final raw =
          frame({
            'type': 'response.created',
            'response': {'id': 'codex', 'output': []},
          }) +
          frame({
            'type': 'response.output_item.added',
            'output_index': 0,
            'item': {'type': 'message', 'role': 'assistant', 'content': []},
          }) +
          frame({
            'type': 'response.output_text.delta',
            'output_index': 0,
            'content_index': 0,
            'delta': 'Codex answer',
          }) +
          frame({
            'type': 'response.completed',
            'response': {
              'id': 'codex',
              'output': [
                {
                  'type': 'message',
                  'role': 'assistant',
                  'content': [
                    {'type': 'output_text', 'text': 'Codex answer'},
                  ],
                },
              ],
            },
          });
      final view = parse(raw, '/v1/responses');
      expect(view.complete, isTrue);
      expect(
        (view.messages!.single.content as List)
            .whereType<TextBlock>()
            .single
            .text,
        'Codex answer',
      );
      final split = SseReassembler();
      for (var i = 0; i < raw.length; i += 7) {
        split.feed(raw.substring(i, (i + 7).clamp(0, raw.length)));
      }
      expect(split.complete, isTrue);
    });

    test('Chat readable partial and finish_reason still require DONE', () {
      final raw = frame({
        'choices': [
          {
            'delta': {'content': 'Hello'},
            'finish_reason': 'stop',
          },
        ],
      });
      final partial = parse(raw);
      expect(partial.complete, isFalse);
      expect(
        (partial.messages!.single.content as List).single,
        isA<TextBlock>(),
      );
      expect(
        parse(
          '$raw'
          'data: [DONE]\n\n',
        ).complete,
        isTrue,
      );
    });

    test('clean empty Chat terminal is complete without a snapshot', () {
      final view = parse('data: [DONE]\n\n');
      expect(view.format, 'chat_completions');
      expect(view.complete, isTrue);
    });

    test('buffered terminal only completes after the frame delimiter', () {
      final r = SseReassembler();
      r.feed('data: [DO');
      expect(r.complete, isFalse);
      r.feed('NE]\n');
      expect(r.complete, isFalse);
      r.feed('\n');
      expect(r.complete, isTrue);
      r.feed(': keepalive\n\n');
      expect(r.complete, isTrue);
    });

    test('Anthropic snapshot alone is partial; message_stop terminates', () {
      final raw = frame({
        'message': {
          'role': 'assistant',
          'content': [
            {'type': 'text', 'text': 'Hello'},
          ],
        },
      }, 'message_start');
      expect(parse(raw).complete, isFalse);
      expect(parse(raw + frame({}, 'message_stop')).complete, isTrue);
      expect(parse(frame({}, 'message_stop')).complete, isTrue);
    });

    for (final terminal in [
      'response.completed',
      'response.done',
      'response.incomplete',
      'response.failed',
    ]) {
      test('$terminal completes even a clean empty response', () {
        final view = parse(
          frame({
            'response': {'object': 'response', 'output': []},
          }, terminal),
        );
        expect(view.complete, isTrue);
        expect(view.messages!.single.content, isEmpty);
      });
    }

    test('Responses in_progress and output items render but stay partial', () {
      final raw =
          frame({
            'response': {'object': 'response', 'output': []},
          }, 'response.in_progress') +
          frame({
            'output_index': 0,
            'item': {
              'type': 'message',
              'content': [
                {'type': 'output_text', 'text': 'Hello'},
              ],
            },
          }, 'response.output_item.done');
      final partial = parse(raw);
      expect(partial.complete, isFalse);
      expect(
        (partial.messages!.single.content as List).single,
        isA<TextBlock>(),
      );
      expect(
        parse(
          raw +
              frame({
                'response': {'output': []},
              }, 'response.done'),
        ).complete,
        isTrue,
      );
    });

    test('Responses output item without a created frame remains readable', () {
      final view = parse(
        frame({
          'item': {
            'type': 'reasoning',
            'summary': [
              {'text': 'Thinking'},
            ],
          },
        }, 'response.output_item.done'),
      );
      expect(view.complete, isFalse);
      expect(
        (view.messages!.single.content as List).single,
        isA<ThinkingBlock>(),
      );
    });

    test('Responses error alone is not a terminal completion marker', () {
      expect(
        parse(frame({'message': 'error'}, 'response.error')).complete,
        isFalse,
      );
    });

    test('Gemini text is partial until finish reason or usage marker', () {
      final raw = frame({
        'candidates': [
          {
            'content': {
              'parts': [
                {'text': 'Hello'},
              ],
            },
          },
        ],
      });
      expect(parse(raw).complete, isFalse);
      expect(
        parse(
          raw +
              frame({
                'candidates': [
                  {'finishReason': 'STOP'},
                ],
              }),
        ).complete,
        isTrue,
      );
      expect(
        parse(
          raw +
              frame({
                'usageMetadata': {'candidatesTokenCount': 1},
              }),
        ).complete,
        isTrue,
      );
      expect(
        parse(frame({'candidates': [], 'usageMetadata': {}})).complete,
        isTrue,
      );
      expect(
        parse(
          raw +
              frame({
                'candidates': [
                  {'finishReason': ''},
                ],
              }),
        ).complete,
        isFalse,
      );
    });
  });

  group('cache usage normalization', () {
    test('raw Responses subtracts cache once; canonical usage does not', () {
      final raw = normaliseUsage({
        'input_tokens': 1000,
        'output_tokens': 20,
        'input_tokens_details': {'cached_tokens': 250},
      })!;
      expect(raw.inputTokens, 750);
      expect(raw.cacheReadInputTokens, 250);
      final canonical = normaliseUsage({
        'input_tokens': 750,
        'cache_read_input_tokens': 250,
      })!;
      expect(canonical.inputTokens, 750);
      expect(canonical.cacheReadInputTokens, 250);
      expect(
        const UsageBlock(inputTokens: 750, cacheReadTokens: 250).cacheHitRate(),
        0.25,
      );
      expect(
        const ModelStatsRow(
          downstreamId: 'd',
          model: 'm',
          inputTokens: 750,
          outputTokens: 20,
          cacheReadTokens: 250,
        ).cacheHitRate,
        0.25,
      );
      final view = buildParsedView(
        rawBody: jsonEncode({
          'object': 'response',
          'output': [],
          'usage': {
            'input_tokens': 1000,
            'input_tokens_details': {'cached_tokens': 250},
          },
        }),
        path: '/v1/responses',
        kind: 'response',
        isStreaming: false,
      );
      expect(view.usage!.inputTokens, 750);
      expect(view.usage!.cacheReadInputTokens, 250);
    });

    test('Chat and Gemini retain their input totals', () {
      for (final usage in [
        {
          'prompt_tokens': 1000,
          'prompt_tokens_details': {'cached_tokens': 250},
        },
        {'promptTokenCount': 1000, 'cachedContentTokenCount': 250},
        {'input_tokens': 1000, 'cache_read_input_tokens': 250},
      ]) {
        final parsed = normaliseUsage(usage)!;
        expect(parsed.inputTokens, 1000);
        expect(parsed.cacheReadInputTokens, 250);
      }
    });

    test('missing counts differ from explicit zero and cache-only usage', () {
      final missing = normaliseUsage({'output_tokens': 3})!;
      expect(missing.inputTokens, isNull);
      expect(missing.cacheReadInputTokens, isNull);
      expect(normaliseUsage({'cached_tokens': 0})!.cacheReadInputTokens, 0);
      expect(normaliseUsage({}), isNull);
    });

    for (final cached in [-1, 0, 1001]) {
      test('Responses cached $cached does not corrupt input totals', () {
        final usage = normaliseUsage({
          'input_tokens': 1000,
          'input_tokens_details': {'cached_tokens': cached},
        })!;
        expect(usage.inputTokens, 1000);
        expect(usage.cacheReadInputTokens, cached);
      });
    }

    test('Responses terminal sparse usage preserves raw input/cache', () {
      String event(String name, Map<String, dynamic> response) =>
          'event: $name\ndata: ${jsonEncode({'response': response})}\n\n';
      final view = buildParsedView(
        rawBody:
            event('response.created', {
              'object': 'response',
              'output': [],
              'usage': {
                'input_tokens': 1000,
                'input_tokens_details': {'cached_tokens': 250},
              },
            }) +
            event('response.completed', {
              'object': 'response',
              'output': [],
              'usage': {'output_tokens': 20},
            }),
        path: '/v1/responses',
        kind: 'response',
        isStreaming: true,
      );
      expect(view.usage!.inputTokens, 750);
      expect(view.usage!.cacheReadInputTokens, 250);
      expect(view.usage!.outputTokens, 20);
    });

    test('Anthropic sparse output and explicit zero preserve presence', () {
      final frames = [
        (
          'message_start',
          {
            'message': {
              'role': 'assistant',
              'content': [],
              'usage': {'input_tokens': 1000, 'cache_read_input_tokens': 250},
            },
          },
        ),
        (
          'message_delta',
          {
            'usage': {'output_tokens': 20},
          },
        ),
        (
          'message_delta',
          {
            'usage': {'cache_read_input_tokens': 0},
          },
        ),
      ];
      final view = buildParsedView(
        rawBody: frames
            .map((f) => 'event: ${f.$1}\ndata: ${jsonEncode(f.$2)}\n\n')
            .join(),
        path: '/v1/messages',
        kind: 'response',
        isStreaming: true,
      );
      expect(view.usage!.inputTokens, 1000);
      expect(view.usage!.outputTokens, 20);
      expect(view.usage!.cacheReadInputTokens, 0);
    });

    test('Gemini sparse output preserves prompt and cache counts', () {
      final frames = [
        {
          'candidates': [],
          'usageMetadata': {
            'promptTokenCount': 1000,
            'cachedContentTokenCount': 250,
          },
        },
        {
          'usageMetadata': {'candidatesTokenCount': 20},
        },
      ];
      final view = buildParsedView(
        rawBody: frames.map((f) => 'data: ${jsonEncode(f)}\n\n').join(),
        path: '/v1beta/models/m:streamGenerateContent',
        kind: 'response',
        isStreaming: true,
      );
      expect(view.usage!.inputTokens, 1000);
      expect(view.usage!.outputTokens, 20);
      expect(view.usage!.cacheReadInputTokens, 250);
    });

    test('Chat sparse streaming updates preserve known counts', () {
      final frames = [
        {
          'choices': [
            {
              'delta': {'content': 'Hi'},
            },
          ],
          'usage': {
            'prompt_tokens': 1000,
            'prompt_tokens_details': {'cached_tokens': 250},
          },
        },
        {
          'choices': [],
          'usage': {'completion_tokens': 0},
        },
      ];
      final view = buildParsedView(
        rawBody: frames.map((f) => 'data: ${jsonEncode(f)}\n\n').join(),
        path: '/v1/chat/completions',
        kind: 'response',
        isStreaming: true,
      );
      expect(view.usage!.inputTokens, 1000);
      expect(view.usage!.cacheReadInputTokens, 250);
      expect(view.usage!.outputTokens, 0);
    });
  });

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

    test('assistant turn with content:null and tool_calls does not throw', () {
      // Regression: an agent loop sends an assistant turn whose `content` is
      // null because the whole payload is the sibling `tool_calls` array.
      // ParsedMessage.content used to be a non-nullable Object, so the cast
      // threw inside build and release builds painted Flutter's gray
      // ErrorWidget in place of the whole Parsed tab.
      final body = {
        'model': 'main-model',
        'messages': [
          {'role': 'user', 'content': 'can you see my screen?'},
          {
            'role': 'assistant',
            'content': null,
            'reasoning_content': 'I should read the screen.',
            'tool_calls': [
              {
                'id': 'call_1',
                'type': 'function',
                'function': {'name': 'screen', 'arguments': '{}'},
              },
            ],
          },
          {
            'role': 'tool',
            'tool_call_id': 'call_1',
            'content': 'Error: screen not available.',
          },
        ],
      };

      final sections = buildRequestSections(body, 'chat_completions', null);
      final messages = (sections.last as MessagesSection).messages;
      expect(messages, hasLength(3));

      final assistant = messages[1];
      expect(assistant.role, 'assistant');
      expect(assistant.content, isNull);
      expect(assistant.toolCalls, isA<List>());

      // The renderer folds the sibling array in, so the turn is not "(empty)".
      expect(normaliseContentBlocks(assistant.content), isEmpty);
      final calls = normaliseToolCalls(assistant.toolCalls);
      expect(calls, hasLength(1));
      final call = calls.single as ToolUseBlock;
      expect(call.id, 'call_1');
      expect(call.name, 'screen');
      expect(call.input, <String, dynamic>{});

      // The result turn keeps the id that links back to the call.
      expect(messages[2].role, 'tool');
      expect(messages[2].toolCallId, 'call_1');
    });

    test('tool_calls arguments stay on the wire when they are not JSON', () {
      final calls = normaliseToolCalls([
        {
          'id': 'call_2',
          'function': {'name': 'bash', 'arguments': '{"partial":'},
        },
        {
          'id': 'call_3',
          'function': {'name': 'bash', 'arguments': ''},
        },
      ]);
      expect((calls[0] as ToolUseBlock).input, '{"partial":');
      // An empty argument string means "no arguments", not malformed JSON.
      expect((calls[1] as ToolUseBlock).input, <String, dynamic>{});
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
    test('preserves already-parsed response blocks through the renderer', () {
      final blocks = <ParsedContentBlock>[
        const TextBlock('Answer'),
        const ThinkingBlock('Thought'),
        const ToolUseBlock(id: 't1', name: 'lookup', input: {}),
        const RawBlock({'type': 'unknown'}),
      ];
      final normalised = normaliseContentBlocks(blocks);
      expect(normalised, orderedEquals(blocks));
      for (final block in blocks) {
        expect(normaliseContentBlocks(block).single, same(block));
      }
    });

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

  group('Responses reasoning', () {
    List<ParsedContentBlock> parseOutput(List<Object?> output) {
      final view = buildParsedView(
        rawBody: jsonEncode({
          'object': 'response',
          'status': 'completed',
          'output': output,
        }),
        path: '/v1/responses',
        kind: 'response',
        isStreaming: false,
      );
      // Use the renderer's entry point, not just the parser's typed list.
      return normaliseContentBlocks(view.messages!.single.content);
    }

    final reasoning = {
      'id': 'rs_1',
      'type': 'reasoning',
      'summary': [
        {'type': 'summary_text', 'text': 'First thought'},
        {'type': 'summary_text', 'text': 'Second thought'},
      ],
    };
    final tool = {
      'id': 'fc_1',
      'type': 'function_call',
      'name': 'lookup',
      'arguments': '{"query":"example"}',
    };
    final message = {
      'type': 'message',
      'role': 'assistant',
      'content': [
        {'type': 'output_text', 'text': 'Answer'},
      ],
    };

    test('prefers summary text over plaintext and encrypted content', () {
      final blocks = parseOutput([
        {
          ...reasoning,
          'content': [
            {'text': 'Do not duplicate plaintext'},
          ],
          'encrypted_content': 'opaque',
        },
      ]);
      expect(blocks, hasLength(1));
      expect(
        (blocks.single as ThinkingBlock).thinking,
        'First thought\nSecond thought',
      );
    });

    test('falls back to plaintext when summary contains no readable text', () {
      final blocks = parseOutput([
        {
          'type': 'reasoning',
          'summary': [
            null,
            {'text': ''},
            {'text': 42},
          ],
          'content': [
            {'type': 'reasoning_text', 'text': 'Plain thought'},
            {'text': 'Continued'},
          ],
        },
      ]);
      expect(
        (blocks.single as ThinkingBlock).thinking,
        'Plain thought\nContinued',
      );
    });

    test('labels encrypted-only reasoning without displaying ciphertext', () {
      final blocks = parseOutput([
        {'type': 'reasoning', 'encrypted_content': 'opaque-secret'},
      ]);
      final text = (blocks.single as ThinkingBlock).thinking;
      expect(text, contains('encrypted reasoning'));
      expect(text, contains('13 characters'));
      expect(text, contains('not readable'));
      expect(text, isNot(contains('opaque-secret')));
    });

    test(
      'keeps reasoning, tool and text in wire order without duplication',
      () {
        final blocks = parseOutput([reasoning, tool, message]);
        expect(blocks, hasLength(3));
        expect(blocks[0], isA<ThinkingBlock>());
        final call = blocks[1] as ToolUseBlock;
        expect(call.id, 'fc_1');
        expect(call.name, 'lookup');
        expect(call.input, {'query': 'example'});
        expect((blocks[2] as TextBlock).text, 'Answer');
      },
    );

    test(
      'preserves unknown output, content and empty reasoning as raw JSON',
      () {
        final unknown = {'type': 'future_item', 'payload': 'activity'};
        final emptyReasoning = {'type': 'reasoning', 'summary': []};
        final refusal = {'type': 'refusal', 'refusal': 'Cannot comply'};
        final blocks = parseOutput([
          unknown,
          emptyReasoning,
          {
            'type': 'message',
            'content': [refusal],
          },
          'unexpected item',
          null,
        ]);
        expect(blocks, hasLength(4));
        expect((blocks[0] as RawBlock).value, unknown);
        expect((blocks[1] as RawBlock).value, emptyReasoning);
        expect((blocks[2] as RawBlock).value, refusal);
        expect((blocks[3] as RawBlock).value, 'unexpected item');
      },
    );

    String event(String type, Map<String, Object?> data) =>
        'event: $type\ndata: ${jsonEncode(data)}\n\n';

    List<ParsedContentBlock> parseStream(String stream) {
      final view = buildParsedView(
        rawBody: stream,
        path: '/v1/responses',
        kind: 'response',
        isStreaming: true,
      );
      expect(view.format, 'responses');
      return normaliseContentBlocks(view.messages!.single.content);
    }

    for (final terminal in [
      'response.completed',
      'response.done',
      'response.incomplete',
      'response.failed',
    ]) {
      for (final output in [null, <Object>[]]) {
        test('$terminal retains done items with terminal output $output', () {
          final stream =
              event('response.created', {
                'response': {'object': 'response', 'output': []},
              }) +
              event('response.output_item.added', {
                'output_index': 0,
                'item': {'id': 'rs_1', 'type': 'reasoning', 'summary': []},
              }) +
              event('response.output_item.done', {
                'output_index': 0,
                'item': reasoning,
              }) +
              event('response.output_item.done', {
                'output_index': 1,
                'item': tool,
              }) +
              event('response.output_item.done', {
                'output_index': 2,
                'item': message,
              }) +
              event(terminal, {
                'response': {
                  'status': terminal.split('.').last,
                  'output': ?output,
                },
              });
          final blocks = parseStream(stream);
          expect(blocks, hasLength(3));
          expect(
            (blocks[0] as ThinkingBlock).thinking,
            'First thought\nSecond thought',
          );
          expect(blocks[1], isA<ToolUseBlock>());
          expect((blocks[2] as TextBlock).text, 'Answer');
        });
      }
    }

    test('authoritative terminal output replaces accumulated items once', () {
      final stream =
          event('response.in_progress', {
            'response': {'output': []},
          }) +
          event('response.output_item.done', {
            'output_index': 0,
            'item': reasoning,
          }) +
          event('response.completed', {
            'response': {
              'status': 'completed',
              'output': [
                {
                  'type': 'reasoning',
                  'summary': [
                    {'text': 'Final thought'},
                  ],
                },
                tool,
                message,
              ],
            },
          });
      final blocks = parseStream(stream);
      expect(blocks, hasLength(3));
      expect((blocks[0] as ThinkingBlock).thinking, 'Final thought');
      expect(blocks[1], isA<ToolUseBlock>());
      expect((blocks[2] as TextBlock).text, 'Answer');
    });

    test('done item renders plaintext reasoning without a summary', () {
      final blocks = parseStream(
        event('response.created', {
              'response': {'output': []},
            }) +
            event('response.output_item.done', {
              'output_index': 0,
              'item': {
                'type': 'reasoning',
                'content': [
                  {'type': 'reasoning_text', 'text': 'Streamed plain thought'},
                ],
              },
            }) +
            event('response.completed', {
              'response': {'status': 'completed'},
            }),
      );
      expect(
        (blocks.single as ThinkingBlock).thinking,
        'Streamed plain thought',
      );
    });

    test('terminal-only reasoning reply renders without earlier events', () {
      final blocks = parseStream(
        event('response.completed', {
          'response': {
            'status': 'completed',
            'output': [reasoning],
          },
        }),
      );
      expect(blocks.single, isA<ThinkingBlock>());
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
      expect(u.cacheReadInputTokens, isNull);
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

    test('coerces token counts serialised as JSON floats', () {
      // Gateways in front of Gemini/Anthropic emit counts as doubles. The
      // daemon's asInt64 truncates, so the client must not throw a TypeError
      // (which blanks the whole Inspect modal in a release build).
      final u = normaliseUsage({'input_tokens': 12.0, 'output_tokens': 34.7});
      expect(u!.inputTokens, 12);
      expect(u.outputTokens, 34);
    });

    test('coerces numeric strings and ignores non-numeric junk', () {
      final u = normaliseUsage({
        'prompt_tokens': '12',
        'completion_tokens': 'x',
      });
      expect(u!.inputTokens, 12);
      expect(u.outputTokens, isNull);
    });

    test('subtracts Responses nested cache from float-typed input', () {
      // subtractCache previously required `input_tokens is int`, so a float
      // skipped the conversion and reported an inflated fresh-input count.
      final u = normaliseUsage({
        'input_tokens': 100.0,
        'input_tokens_details': {'cached_tokens': 40.0},
      });
      expect(u!.inputTokens, 60);
      expect(u.cacheReadInputTokens, 40);
    });

    test('does not subtract cache when it exceeds the total', () {
      final u = normaliseUsage({
        'input_tokens': 10,
        'input_tokens_details': {'cached_tokens': 99},
      });
      expect(u!.inputTokens, 10);
    });
  });

  group('lenient field coercion', () {
    test('asString accepts scalars and rejects collections', () {
      expect(asString('x'), 'x');
      expect(asString(7), '7');
      expect(asString(1.5), '1.5');
      expect(asString(true), 'true');
      expect(asString(null), isNull);
      expect(asString([1]), isNull);
      expect(asString({'a': 1}), isNull);
    });

    test('asInt truncates doubles and parses numeric strings', () {
      expect(asInt(7), 7);
      expect(asInt(7.9), 7);
      expect(asInt('42'), 42);
      expect(asInt('4.2'), 4);
      expect(asInt(null), isNull);
      expect(asInt('x'), isNull);
      expect(asInt([1]), isNull);
    });

    test('a mistyped finish_reason degrades instead of throwing', () {
      final resp = buildParsedView(
        rawBody: jsonEncode({
          'choices': [
            {
              'message': {'content': 'hi'},
              'finish_reason': 3,
            },
          ],
        }),
        path: '/v1/chat/completions',
        kind: 'response',
        isStreaming: false,
      );
      expect(resp.messages!.single.finishReason, '3');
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
