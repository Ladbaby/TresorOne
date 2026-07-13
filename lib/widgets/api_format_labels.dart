import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

/// Renders a list of provider logos with human-readable labels in small
/// rounded pills, matching the Tresor web UI's "icon + label" format chips.
/// Unknown format ids are silently skipped, so adding a new format on the
/// server won't break old clients.
class ApiFormatLabels extends StatelessWidget {
  final List<String> formats;
  final double iconSize;
  final double spacing;

  const ApiFormatLabels({
    required this.formats,
    this.iconSize = 18,
    this.spacing = 4,
    super.key,
  });

  /// Background tint applied behind each logo. Anthropic uses a warm tan
  /// to make the brown A-monogram legible; the rest stay on a white card.
  static Color? _iconBackgroundFor(String format) {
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

  /// Pill background and text color for the format. Mirrors the Tresor
  /// web UI's `.format-pill` palette. Dark-mode variants use higher-
  /// contrast backgrounds and brighter text colors so the pills stay
  /// legible on the dark surface.
  (Color background, Color foreground)? _pillColors(
    BuildContext context,
    String format,
  ) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    switch (format) {
      case 'anthropic':
        return isDark
            ? (const Color(0xFF4a2d00), const Color(0xFFd29922))
            : (const Color(0xFFfff8c2), const Color(0xFFa0753d));
      case 'openai':
      case 'openai-completions':
        return isDark
            ? (const Color(0xFF3a3a3a), Colors.white)
            : (const Color(0xFFeff1f3), const Color(0xFF000000));
      case 'openai_responses':
      case 'openai-responses':
        return isDark
            ? (const Color(0xFF1c3d7a), const Color(0xFF58a6ff))
            : (const Color(0xFFddf0ff), const Color(0xFF0969da));
      case 'google':
        return isDark
            ? (const Color(0xFF0d3320), const Color(0xFF7ee2a8))
            : (const Color(0xFFe6f4ea), const Color(0xFF1f8e3d));
      default:
        return null;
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

  static String _labelFor(String format) {
    switch (format) {
      case 'anthropic':
        return 'Anthropic';
      case 'openai':
      case 'openai-completions':
        return 'OpenAI';
      case 'openai_responses':
      case 'openai-responses':
        return 'OpenAI Responses';
      case 'gemini':
        return 'Google Gemini';
      case 'google':
        return 'Google';
      default:
        return format;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pills = <Widget>[];
    for (final f in formats) {
      final asset = _assetFor(f);
      if (asset == null) continue;
      final colors =
          _pillColors(context, f) ??
          (
            theme.colorScheme.surfaceContainerHighest,
            theme.colorScheme.onSurface,
          );
      pills.add(
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          decoration: BoxDecoration(
            color: colors.$1,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: iconSize,
                height: iconSize,
                decoration: BoxDecoration(
                  color: _iconBackgroundFor(f),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SvgPicture.asset(asset, fit: BoxFit.contain),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                _labelFor(f),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: colors.$2,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (pills.isEmpty) return const SizedBox.shrink();
    return Wrap(spacing: spacing, runSpacing: spacing, children: pills);
  }
}
