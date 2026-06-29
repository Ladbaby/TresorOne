import 'package:flutter/material.dart';

/// Log level badge with color coding matching the Tresor web UI:
/// debug=grey, info=blue, warn=amber, error=red. Unknown levels fall
/// through to the info color.
class LogLevelBadge extends StatelessWidget {
  final String level;

  const LogLevelBadge({required this.level, super.key});

  Color get _color {
    switch (level.toLowerCase()) {
      case 'debug':
        return const Color(0xFF6b7280);
      case 'warn':
        return const Color(0xFFd49e00);
      case 'error':
        return const Color(0xFFdc2626);
      case 'info':
      default:
        return const Color(0xFF1f6feb);
    }
  }

  @override
  Widget build(BuildContext context) {
    final color = _color;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        level.toUpperCase(),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.bold,
          fontSize: 10,
        ),
      ),
    );
  }
}
