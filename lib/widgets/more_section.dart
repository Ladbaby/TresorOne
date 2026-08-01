import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Section header for grouped settings, with a subtle divider above.
///
/// Mirrors FlClash's [ListHeader] pattern — title rendered with accent
/// color and bold weight, optional subtitle in muted body text.
class MoreSectionHeader extends StatelessWidget {
  final String title;
  final String? subtitle;

  const MoreSectionHeader({
    required this.title,
    this.subtitle,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 12, bottom: 4),
            child: Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.bold,
                color: context.accent,
              ),
            ),
          ),
          if (subtitle != null) ...[
            const SizedBox(height: 2),
            Text(
              subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
            const SizedBox(height: 8),
          ],
        ],
      ),
    );
  }
}

/// Tappable list item for navigating to secondary pages.
///
/// Renders a ListTile with icon, label, optional subtitle, and a trailing
/// chevron — matching FlClash's [ListItem.open] pattern adapted to
/// TresorOne's design language.
class MoreNavigationItem extends StatelessWidget {
  final String label;
  final String? subtitle;
  final IconData icon;
  final VoidCallback onTap;

  const MoreNavigationItem({
    required this.label,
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
        label,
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

/// Card wrapper for a group of settings or navigation items.
///
/// Wraps child widgets in a [Card] with consistent padding, used to
/// visually group related settings sections.
class SettingsGroup extends StatelessWidget {
  final String title;
  final String? subtitle;
  final List<Widget> children;

  const SettingsGroup({
    required this.title,
    this.subtitle,
    required this.children,
    super.key,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            MoreSectionHeader(title: title, subtitle: subtitle),
            ...children,
          ],
        ),
      ),
    );
  }
}
