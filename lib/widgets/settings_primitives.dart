import 'package:flutter/material.dart';

import 'help_icon.dart';

/// Section header with icon, used to group settings controls and sub-page
/// sections.
class SectionHeader extends StatelessWidget {
  final String label;
  final IconData icon;
  final String? tooltip;

  const SectionHeader({
    super.key,
    required this.label,
    required this.icon,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Row(
      children: [
        Icon(icon, color: scheme.onSurfaceVariant, size: 20),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            label,
            style: Theme.of(
              context,
            ).textTheme.titleSmall?.copyWith(color: scheme.onSurfaceVariant),
          ),
        ),
        if (tooltip != null) ...[
          const SizedBox(width: 6),
          HelpIcon(message: tooltip!),
        ],
      ],
    );
  }
}

/// Selectable card matching
/// Uses OutlinedButton for proper hover/press states.
/// Unselected: surfaceContainerLow bg + surfaceContainerHighest border.
/// Selected: secondaryContainer bg + primary border.
class SelectableCard extends StatelessWidget {
  final bool selected;
  final VoidCallback onTap;
  final Widget child;

  const SelectableCard({
    super.key,
    required this.selected,
    required this.onTap,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final bgColor = selected
        ? scheme.secondaryContainer
        : scheme.surfaceContainerLow;
    final fgColor = selected
        ? scheme.onSecondaryContainer
        : scheme.onSurfaceVariant;

    return OutlinedButton(
      onPressed: onTap,
      style: OutlinedButton.styleFrom(
        padding: EdgeInsets.zero,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        backgroundColor: bgColor,
        foregroundColor: fgColor,
        side: BorderSide(
          color: selected ? scheme.primary : scheme.surfaceContainerHighest,
          width: 1.5,
        ),
      ),
      child: child,
    );
  }
}
