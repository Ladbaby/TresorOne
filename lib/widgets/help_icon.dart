import 'package:flutter/material.dart';

/// Small circular `?` help icon that shows [message] on hover/long-press.
///
/// Mirrors the `?` help affordance used in the Tresor web UI. Pair with a
/// label or section header to give users an inline explanation of an
/// unfamiliar setting without leaving the page.
///
/// Use [size] to scale the icon down for tight contexts (default 16). Use
/// [color] to override the icon's foreground; defaults to a muted
/// on-surface tone.
class HelpIcon extends StatelessWidget {
  /// Tooltip body shown when the user hovers or long-presses the icon.
  final String message;

  /// Icon diameter in logical pixels. Default 16 — matches the small
  /// inline icons used elsewhere in the app.
  final double size;

  /// Foreground color for the `?` glyph. Defaults to a muted on-surface
  /// tone so the help icon doesn't compete with primary content.
  final Color? color;

  const HelpIcon({
    required this.message,
    this.size = 16,
    this.color,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final defaultColor = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    return Tooltip(
      message: message,
      preferBelow: false,
      waitDuration: const Duration(milliseconds: 300),
      child: MouseRegion(
        cursor: SystemMouseCursors.help,
        child: Icon(
          Icons.help_outline,
          size: size,
          color: color ?? defaultColor,
        ),
      ),
    );
  }
}
