import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../core/fonts.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../models/alias.dart';
import 'choice_menu.dart';

/// Localized display label for a routing mode.
///
/// [AliasRouteMode.label] is stable English data — only this mapping is
/// translated, so it lives beside the picker that displays it.
String aliasRouteModeLabel(AppLocalizations l10n, AliasRouteMode mode) =>
    switch (mode) {
      AliasRouteMode.defaultMode => l10n.aliasRouteModeDefault,
      AliasRouteMode.loadBalance => l10n.aliasRouteModeLoadBalance,
      AliasRouteMode.fallback => l10n.aliasRouteModeFallback,
    };

/// The routing-mode trigger (`Default` / `Load Balance` / `Fallback`).
///
/// [compact] drops the "Routing" caption: the trigger's semantics label already
/// announces what it changes, and on a phone that caption was the expensive
/// half of the control — it forced the trigger onto its own line and ate width
/// the group name needed.
class AliasRoutingPicker extends StatelessWidget {
  final AliasRouteMode value;
  final bool compact;
  final bool enabled;
  final ValueChanged<AliasRouteMode> onChanged;

  const AliasRoutingPicker({
    super.key,
    required this.value,
    required this.onChanged,
    this.compact = false,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (!compact) ...[
          Text(
            l10n.aliasRoutingLabel,
            style: Theme.of(
              context,
            ).textTheme.bodySmall?.copyWith(color: colors.onSurfaceVariant),
          ),
          const SizedBox(width: 8),
        ],
        ChoiceMenu<AliasRouteMode>(
          value: value,
          enabled: enabled,
          dense: compact,
          // A fixed label column keeps the trigger's width steady as the mode
          // changes, so the row does not shift under the pointer. It is sized
          // for the longest label ("Load Balance") and not a pixel more: the
          // trigger shares its row with the group name and three action
          // buttons, and an over-wide trigger tipped that row past its bounds
          // on narrow, long-and-thin devices.
          // Wide mode holds a fixed label column so the row does not shift as
          // the mode changes. Compact mode passes null and instead wraps the
          // control in an [IntrinsicWidth] (see the caller): without a bound,
          // the label's [Flexible] would take the whole row and the picker
          // would grow, not shrink.
          labelWidth: compact ? null : 96,
          minWidth: compact ? 0 : 116,
          semanticsLabel: l10n.aliasRoutingLabel,
          options: [
            for (final mode in AliasRouteMode.values)
              ChoiceOption(value: mode, label: aliasRouteModeLabel(l10n, mode)),
          ],
          onChanged: onChanged,
        ),
      ],
    );
  }
}

/// The `Priority N` caption plus the ↑/↓ reorder pair above an option tile.
///
/// Only load-balance and fallback groups show it: a default-mode group routes
/// to a single active option, so option order carries no meaning there.
class AliasPriorityControls extends StatelessWidget {
  final Alias alias;
  final int index;
  final int count;
  final bool enabled;
  final bool dense;
  final ValueChanged<int> onMove;

  const AliasPriorityControls({
    super.key,
    required this.alias,
    required this.index,
    required this.count,
    required this.onMove,
    this.enabled = true,
    this.dense = false,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final label = Text(
      l10n.aliasPriority(index + 1),
      style: dense ? theme.textTheme.labelSmall : null,
      // Dense mode lives inside the graph's fixed-width node, where a longer
      // translation or an enlarged system font would otherwise push the arrows
      // out of the card. The rank still reads from the stack's position.
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
    return Row(
      children: [
        if (dense) Flexible(child: label) else label,
        const Spacer(),
        _arrow(
          context,
          tooltip: l10n.aliasMoveUp(alias.outputModelId),
          icon: Icons.arrow_upward,
          onPressed: !enabled || index == 0 ? null : () => onMove(-1),
        ),
        _arrow(
          context,
          tooltip: l10n.aliasMoveDown(alias.outputModelId),
          icon: Icons.arrow_downward,
          onPressed: !enabled || index == count - 1 ? null : () => onMove(1),
        ),
      ],
    );
  }

  Widget _arrow(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    final button = IconButton(
      tooltip: tooltip,
      icon: Icon(icon, size: dense ? 14 : 18),
      visualDensity: dense ? VisualDensity.compact : null,
      constraints: dense
          ? const BoxConstraints.tightFor(width: 24, height: 24)
          : null,
      padding: dense ? EdgeInsets.zero : null,
      onPressed: onPressed,
    );
    // Dense mode is inside a fixed-height graph node, where an IconButton's
    // default 48 px minimum tap target is taller than the row can spare.
    return dense
        ? IconButtonTheme(
            data: IconButtonThemeData(
              style: IconButton.styleFrom(
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            child: button,
          )
        : button;
  }
}

/// The priority controls, stacked vertically for the routing graph's narrow
/// left rail.
///
/// The card view has a full-width row above each option, where the rank, the
/// two arrows and the card itself line up horizontally. A graph node is only
/// ~216 px wide and its rail has to share that width with the model and
/// provider lines, so the same three controls stack: rank on top, arrows below.
class AliasPriorityRail extends StatelessWidget {
  final Alias alias;
  final int index;
  final int count;
  final bool enabled;
  final ValueChanged<int> onMove;

  const AliasPriorityRail({
    super.key,
    required this.alias,
    required this.index,
    required this.count,
    required this.onMove,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    // Narrower than the card view's row by necessity: the rail shares a ~216 px
    // node with two text lines and two arrow buttons, so the caption shrinks to
    // the bare rank. The word "Priority" stays available to screen readers and
    // in the arrows' tooltips; on screen the vertical stack is the ordering.
    return SizedBox(
      width: 22,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Semantics(
            label: l10n.aliasPriority(index + 1),
            child: Text(
              '${index + 1}',
              maxLines: 1,
              overflow: TextOverflow.clip,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
            ),
          ),
          _railArrow(
            context,
            tooltip: l10n.aliasMoveUp(alias.outputModelId),
            icon: Icons.arrow_upward,
            onPressed: !enabled || index == 0 ? null : () => onMove(-1),
          ),
          _railArrow(
            context,
            tooltip: l10n.aliasMoveDown(alias.outputModelId),
            icon: Icons.arrow_downward,
            onPressed: !enabled || index == count - 1 ? null : () => onMove(1),
          ),
        ],
      ),
    );
  }

  Widget _railArrow(
    BuildContext context, {
    required String tooltip,
    required IconData icon,
    required VoidCallback? onPressed,
  }) {
    return IconButtonTheme(
      data: IconButtonThemeData(
        style: IconButton.styleFrom(
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
        ),
      ),
      child: IconButton(
        tooltip: tooltip,
        icon: Icon(icon, size: 13),
        visualDensity: VisualDensity.compact,
        constraints: const BoxConstraints.tightFor(width: 22, height: 20),
        padding: EdgeInsets.zero,
        onPressed: onPressed,
      ),
    );
  }
}

/// The `+ Option` and delete-group buttons that sit at the end of a group
/// header — shared by the card view's expandable header and the routing-graph
/// view's fixed header.
class AliasGroupActionButtons extends StatelessWidget {
  final String inputModelId;
  final bool enabled;
  final VoidCallback onDelete;

  const AliasGroupActionButtons({
    super.key,
    required this.inputModelId,
    required this.onDelete,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        TextButton.icon(
          icon: const Icon(Icons.add_circle_outline, size: 16),
          label: Text(l10n.aliasOptionButton),
          onPressed: enabled
              ? () {
                  final encoded = Uri.encodeQueryComponent(inputModelId);
                  context.push('/aliases/new?inputModel=$encoded');
                }
              : null,
          style: TextButton.styleFrom(foregroundColor: context.accent),
        ),
        IconButton(
          icon: const Icon(Icons.delete_outline, size: 18, color: Colors.red),
          onPressed: enabled ? onDelete : null,
          tooltip: l10n.aliasDeleteGroupTooltip,
        ),
      ],
    );
  }
}

/// One name pill.
///
/// With [onRemove] the chip is editable (the card view's announced-names
/// editor); without it the chip is read-only, which is what the routing graph
/// shows under the alias pill.
class AliasNameChip extends StatelessWidget {
  final String name;
  final VoidCallback? onRemove;

  /// Disables the `×` while a save is in flight, without hiding it — the
  /// control keeping its place is what stops the row from jumping.
  final bool busy;

  const AliasNameChip({
    super.key,
    required this.name,
    this.onRemove,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final editable = onRemove != null;
    return Container(
      decoration: BoxDecoration(
        // Use `accentSurface`/`onAccentSurface` so the chip stays a
        // dark, tonally-consistent tint of the user's accent in dark
        // mode instead of the bright `colorScheme.primary` (which
        // looks like a neon pill against the dark surface).
        color: context.accentSurface,
        borderRadius: BorderRadius.circular(999),
      ),
      padding: EdgeInsets.fromLTRB(10, 4, editable ? 4 : 10, 4),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            name,
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: monoFontFamily,
              fontFamilyFallback: kMonoFontFamilyFallback,
              fontWeight: FontWeight.w600,
              color: context.onAccentSurface,
            ),
          ),
          if (editable) ...[
            const SizedBox(width: 4),
            InkWell(
              borderRadius: BorderRadius.circular(999),
              onTap: busy ? null : onRemove,
              child: Padding(
                padding: const EdgeInsets.all(4),
                child: Icon(
                  Icons.close,
                  size: 14,
                  color: context.onAccentSurface.withValues(alpha: 0.95),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
