import 'package:flutter/material.dart';

import '../core/theme.dart';

/// A ListTile entry for settings navigation.
///
/// Displays an icon, title, optional subtitle, and a trailing chevron.
/// Tapping navigates to the target page via [onTap].
///
/// Mimics FlClash's [ListItem] pattern adapted to TresorOne's design language.
class SettingsEntry extends StatelessWidget {
  final String title;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const SettingsEntry({
    required this.title,
    this.subtitle,
    required this.icon,
    required this.onTap,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, color: context.accent, size: 22),
      title: Text(
        title,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w500,
        ),
      ),
      subtitle: subtitle != null
          ? Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            )
          : null,
      trailing: Icon(
        Icons.chevron_right,
        color: theme.colorScheme.onSurface.withValues(alpha: 0.4),
        size: 20,
      ),
      onTap: onTap,
      minTileHeight: 56,
    );
  }
}
