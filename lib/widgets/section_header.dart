import 'package:flutter/material.dart';

import '../core/theme.dart';
import 'help_icon.dart';

/// Section header with title and optional subtitle.
///
/// Pass [tooltip] to render a `?` help icon next to the title — used to
/// give users a brief explanation of an unfamiliar section without
/// cluttering the screen.
class SectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;
  final String? tooltip;

  const SectionHeader({
    required this.title,
    this.subtitle,
    this.tooltip,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Flexible(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.bold,
                  color: context.accent,
                ),
              ),
            ),
            if (tooltip != null) ...[
              const SizedBox(width: 6),
              HelpIcon(message: tooltip!),
            ],
          ],
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 2),
          Text(
            subtitle!,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
        ],
      ],
    );
  }
}
