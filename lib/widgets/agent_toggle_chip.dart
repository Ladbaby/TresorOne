import 'package:flutter/material.dart';

import 'client_app_icon.dart';

/// One agent's tick box, as a chip.
///
/// Shared by the install card (pick agents for a fresh import), every skill row
/// (pick agents for that skill), the New skill dialog and the MCP server
/// editor, so the brand mark and the tap target are the same wherever an agent
/// is picked.
///
/// The brand mark comes from [ClientAppIcon] with the same slug the client
/// profiles page uses, which falls back to [Icons.widgets_outlined] for the
/// shared `~/.agents` folder that has no brand of its own.
class AgentToggleChip extends StatelessWidget {
  final String label;

  /// Brand mark slug; null draws the fallback glyph instead.
  final String? iconSlug;

  final bool selected;

  /// Set when the agent has its own entry where ours would go: the chip is
  /// shown locked rather than tappable, because tapping it would have to delete
  /// someone else's folder.
  final bool foreign;

  /// Set when the agent's folder is not on this machine: the chip is drawn
  /// muted, never ticked, and not tappable.
  final bool missing;

  final bool busy;
  final String? tooltip;
  final VoidCallback? onTap;

  const AgentToggleChip({
    super.key,
    required this.label,
    required this.iconSlug,
    required this.selected,
    required this.onTap,
    this.foreign = false,
    this.missing = false,
    this.busy = false,
    this.tooltip,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    // A missing agent's mark stays its own colours: the brand does the
    // identifying, the muted name and the un-ticked chip do the saying.
    final ink = missing
        ? scheme.onSurfaceVariant.withValues(alpha: 0.55)
        : (selected ? scheme.onSecondaryContainer : scheme.onSurfaceVariant);

    return Tooltip(
      message: tooltip ?? label,
      child: InkWell(
        onTap: busy || foreign || missing ? null : onTap,
        borderRadius: BorderRadius.circular(999),
        child: Container(
          decoration: BoxDecoration(
            color: selected ? scheme.secondaryContainer : Colors.transparent,
            border: Border.all(
              color: selected
                  ? scheme.primary
                  : scheme.outlineVariant.withValues(alpha: missing ? 0.5 : 1),
            ),
            borderRadius: BorderRadius.circular(999),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Opacity(
                opacity: missing ? 0.6 : 1,
                child: ClientAppIcon(
                  slug: iconSlug,
                  fallback: Icons.widgets_outlined,
                  size: 14,
                ),
              ),
              const SizedBox(width: 6),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(color: ink),
              ),
              if (foreign) ...[
                const SizedBox(width: 4),
                Icon(Icons.lock_outline, size: 12, color: scheme.outline),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
