import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/icon_registry.dart';

void main() {
  test('IconRegistry resolves OpenAI variants case-insensitively', () {
    expect(
      IconRegistry.resolveLocal('gpt-4'),
      'assets/icons/openai-completions.svg',
    );
    expect(
      IconRegistry.resolveLocal('GPT-4o'),
      'assets/icons/openai-completions.svg',
    );
    expect(
      IconRegistry.resolveLocal('o1-preview'),
      'assets/icons/openai-completions.svg',
    );
    expect(
      IconRegistry.resolveLocal('dall-e-3'),
      'assets/icons/openai-completions.svg',
    );
    expect(
      IconRegistry.resolveLocal('text-embedding-3-small'),
      'assets/icons/openai-completions.svg',
    );
  });

  test('IconRegistry resolves Anthropic variants case-insensitively', () {
    expect(
      IconRegistry.resolveLocal('claude-3-opus'),
      'assets/icons/anthropic.svg',
    );
    expect(
      IconRegistry.resolveLocal('Claude-Sonnet-4'),
      'assets/icons/anthropic.svg',
    );
  });

  test('IconRegistry resolves Google variants', () {
    expect(
      IconRegistry.resolveLocal('gemini-1.5-pro'),
      'assets/icons/google.svg',
    );
    expect(IconRegistry.resolveLocal('imagen-3'), 'assets/icons/google.svg');
  });

  test('IconRegistry resolves OpenAI Responses', () {
    expect(
      IconRegistry.resolveLocal('openai_responses'),
      'assets/icons/openai-responses.svg',
    );
    expect(
      IconRegistry.resolveLocal('openai-responses'),
      'assets/icons/openai-responses.svg',
    );
  });

  test('IconRegistry returns null for empty input', () {
    expect(IconRegistry.resolveLocal(''), isNull);
  });
}
