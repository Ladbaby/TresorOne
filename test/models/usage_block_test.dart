import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/models/log_entry.dart';
import 'package:tresor_one/models/usage_block.dart';

void main() {
  group('UsageBlock.cacheHitRate', () {
    test('Anthropic: cached / (input + cached + creation)', () {
      // 200 cached + 100 fresh input + 50 newly created = 350 total prompt.
      // Hit rate = 200 / 350 ≈ 0.5714.
      final usage = UsageBlock(
        inputTokens: 100,
        cacheReadTokens: 200,
        cacheCreationTokens: 50,
        outputTokens: 300,
      );
      final rate = usage.cacheHitRate();
      expect(rate, isNotNull);
      expect(rate!, closeTo(0.5714, 0.0001));
    });

    test('OpenAI: cached_tokens / input_tokens (cached is part of input)', () {
      // OpenAI's prompt_tokens includes the cached portion.
      // input_tokens = 1000, cached_tokens = 250 → 0.25.
      final usage = UsageBlock(
        inputTokens: 1000,
        cachedTokens: 250,
        outputTokens: 500,
      );
      final rate = usage.cacheHitRate();
      expect(rate, isNotNull);
      expect(rate!, closeTo(0.25, 0.0001));
    });

    test('Anthropic zero cache hit is a real 0.0, not null', () {
      // The upstream reported a cache_read of 0 but did supply the
      // field — that's a real answer, not "no information".
      final usage = UsageBlock(inputTokens: 100, cacheReadTokens: 0);
      expect(usage.cacheHitRate(), 0.0);
    });

    test('No cache field present returns null (renders cache N/A)', () {
      final usage = UsageBlock(inputTokens: 100, outputTokens: 200);
      expect(usage.cacheHitRate(), isNull);
    });

    test('Zero total prompt returns null (avoid divide-by-zero)', () {
      final usage = UsageBlock(cacheReadTokens: 0, cachedTokens: 0);
      expect(usage.cacheHitRate(), isNull);
    });

    test(
      'OpenAI path takes precedence when both OpenAI and Anthropic present',
      () {
        // Mixed/unusual shape: cached_tokens set → use OpenAI formula.
        final usage = UsageBlock(
          inputTokens: 200,
          cacheReadTokens: 50,
          cachedTokens: 80,
        );
        final rate = usage.cacheHitRate();
        expect(rate, isNotNull);
        expect(rate!, closeTo(80 / 200, 0.0001));
      },
    );

    test('LogEntry round-trips usage block', () {
      final json = {
        'id': 1,
        'timestamp': '2026-07-08T13:00:36Z',
        'method': 'POST',
        'path': '/v1/messages',
        'model': 'claude-sonnet-4',
        'model_resolved': 'claude-sonnet-4-20250514',
        'downstream_id': 'anthropic',
        'downstream_name': 'Anthropic',
        'status': 200,
        'duration': 1234,
        'usage': {
          'input_tokens': 100,
          'cache_read_input_tokens': 200,
          'cache_creation_input_tokens': 50,
          'output_tokens': 300,
        },
      };
      final entry = LogEntry.fromJson(json);
      expect(entry.usage, isNotNull);
      expect(entry.usage!.cacheReadTokens, 200);
      expect(entry.usage!.cacheHitRate(), closeTo(0.5714, 0.0001));
    });

    test('LogEntry with no usage field still deserializes (usage == null)', () {
      // Old daemons or non-capture-payloads mode don't send `usage`.
      final json = {
        'id': 1,
        'timestamp': '2026-07-08T13:00:36Z',
        'method': 'POST',
        'path': '/v1/messages',
        'model': 'claude-sonnet-4',
        'status': 200,
        'duration': 1234,
      };
      final entry = LogEntry.fromJson(json);
      expect(entry.usage, isNull);
    });
  });
}
