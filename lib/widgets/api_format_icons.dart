import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders small provider logos (Anthropic, OpenAI Completions, OpenAI
/// Responses, Google) matching the Tresor web UI. Unknown format ids are
/// silently skipped, so adding a new format on the server won't break old
/// clients — the icon just won't appear until this widget is updated.
class ApiFormatIcons extends StatelessWidget {
  final List<String> formats;
  final double size;
  final double spacing;

  const ApiFormatIcons({
    required this.formats,
    this.size = 25,
    this.spacing = 4,
    super.key,
  });

  /// Background tint applied behind each logo. Anthropic uses a warm tan
  /// to make the brown A-monogram legible; the rest stay on a white card
  /// to match the Tresor web UI's `.format-icon` CSS rules.
  static Color? _backgroundFor(String format) {
    switch (format) {
      case 'anthropic':
        return const Color(0xFFca9f7b);
      case 'openai':
      case 'openai-completions':
        return const Color(0xFF000000);
      default:
        return Colors.white;
    }
  }

  static String? _assetFor(String format) {
    switch (format) {
      case 'anthropic':
        return 'assets/icons/anthropic.svg';
      case 'openai':
      case 'openai-completions':
        return 'assets/icons/openai-completions.svg';
      case 'openai_responses':
      case 'openai-responses':
        return 'assets/icons/openai-responses.svg';
      case 'gemini':
      case 'google':
        return 'assets/icons/google.svg';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final rendered = <Widget>[];
    for (final f in formats) {
      final asset = _assetFor(f);
      if (asset == null) continue;
      final background = _backgroundFor(f);
      rendered.add(
        Container(
          width: size,
          height: size,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(8),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SvgPicture.asset(asset, fit: BoxFit.contain),
          ),
        ),
      );
    }
    if (rendered.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: spacing, children: rendered);
  }
}
