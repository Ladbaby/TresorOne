import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tresor_one/widgets/icon_registry.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('provider display names resolve including bare OpenAI and MiniMax', () {
    for (final name in [
      'openai',
      'OpenAI API',
      ' OPENAI\tAPI ',
      'openai-compatible',
    ]) {
      expect(
        IconRegistry.resolveLocal(name),
        'assets/icons/openai-completions.svg',
      );
    }
    for (final name in [
      'MiniMax',
      'Minimax API',
      'minimax-m2.5',
      'MINIMAX\tAPI',
    ]) {
      expect(IconRegistry.resolveLocal(name), 'assets/icons/minimax-color.svg');
    }
  });

  test('specific Responses icon takes precedence over OpenAI brand', () {
    for (final name in [
      'OPENAI_RESPONSES API',
      'OpenAI-Responses',
      'openai_responses-gpt-4o',
    ]) {
      expect(
        IconRegistry.resolveLocal(name),
        'assets/icons/openai-responses.svg',
      );
    }
  });

  test('versioned provider names retain their vendor icons', () {
    for (final name in [
      'openai3.5 API',
      'openai3.5\tAPI',
      'openai3.5\nAPI',
      'claude3.5 API',
      'minimax3.5 API',
    ]) {
      final expected = name.startsWith('openai')
          ? 'openai-completions'
          : name.startsWith('claude')
          ? 'anthropic'
          : 'minimax-color';
      expect(IconRegistry.resolveLocal(name), 'assets/icons/$expected.svg');
    }
  });

  test('unknown and non-letter vendor names have no local fallback', () {
    for (final name in [
      '',
      '   ',
      '123 API',
      ' - ',
      'unknown API',
      'deepseek-v3',
    ]) {
      expect(IconRegistry.resolveLocal(name), isNull);
    }
  });

  test('every registered asset is bundled and decodes as SVG', () async {
    for (final asset in IconRegistry.vendorSlugs.values) {
      final svg = await rootBundle.loadString(asset);
      expect(svg, contains('<svg'));
      final picture = await vg.loadPicture(SvgStringLoader(svg), null);
      picture.picture.dispose();
    }
  });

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
      'assets/icons/gemini.svg',
    );
    expect(IconRegistry.resolveLocal('imagen-3'), 'assets/icons/gemini.svg');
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
