import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/fonts.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../models/alias.dart';
import '../providers/alias_provider.dart';
import '../providers/downstream_provider.dart';
import '../utils/haptic_feedback.dart';
import 'confirm_dialog.dart';
import 'model_icon.dart';

/// A single alias option card.
///
/// Layout (matches the reference screenshot):
///   ┌─────────────────────────────────┐
///   │ model-id (bold, monospace)    × │   ← close button (delete)
///   │ [icon] Provider                │   ← provider in same row
///   └─────────────────────────────────┘
///
/// Tapping anywhere on the card (except the close button) activates the
/// alias. The card stretches to fill its allocated slot.
///
/// [dense] tightens the padding and shrinks the icons so the card fits the
/// height the routing graph allocates to a node.
///
/// [leading] puts a control rail against the card's left edge, vertically
/// centred: the routing graph puts its activate dot there, or its priority
/// arrows for the modes that have no single active option. Siting it on the
/// left rather than under the text keeps the identifier and provider lines
/// together as one readable block and lets the card be much shorter. Both
/// parameters default off, which is the card view's original rendering.
class AliasOptionCard extends ConsumerWidget {
  final Alias alias;
  final bool supportsActivation;
  final bool dense;
  final Widget? leading;

  const AliasOptionCard({
    super.key,
    required this.alias,
    required this.supportsActivation,
    this.dense = false,
    this.leading,
  });

  Future<void> _handleDelete(BuildContext context, WidgetRef ref) async {
    final l10n = context.l10n;
    final confirmed = await showConfirmDialog(
      context: context,
      title: l10n.aliasDeleteAliasTitle,
      message: l10n.aliasDeleteAliasMessage(
        alias.outputModelId,
        alias.inputModelId,
      ),
    );
    if (confirmed) {
      feedBack();
      ref.read(aliasesProvider.notifier).delete(alias.id);
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final colorScheme = Theme.of(context).colorScheme;
    final theme = Theme.of(context);
    final downstreams = ref.watch(downstreamsProvider);
    final available =
        !downstreams.hasError &&
        downstreams.value?.any(
              (d) => d.id == alias.downstreamId && d.isEnabled,
            ) ==
            true;
    final isActive = supportsActivation && alias.isActive && available;

    // In dark mode [context.accent] (`colorScheme.primary`) is still a
    // bright saturated seed color, so painting it as a card background
    // looks like a neon sticker on a near-black surface. We swap to
    // `accentSurface`/`onAccentSurface` (Material 3's
    // primaryContainer/onPrimaryContainer role pair), which the
    // framework generates as a darker tint of the same seed with a
    // light-tint foreground — the card stays tonally consistent with
    // the user's accent in either brightness.
    final bgColor = isActive
        ? context.accentSurface
        : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3);
    final borderColor = isActive
        ? context.accentSurface
        : colorScheme.outline.withValues(alpha: 0.2);
    final textColor = isActive
        ? context.onAccentSurface
        : colorScheme.onSurface;
    final mutedColor = isActive
        ? context.onAccentSurface.withValues(alpha: 0.85)
        : colorScheme.onSurface.withValues(alpha: 0.65);

    final rows = <Widget>[
      // Row 1: model icon + model id + close button
      Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          ModelIcon(modelId: alias.outputModelId, size: dense ? 20 : 22),
          SizedBox(width: dense ? 6 : 8),
          Expanded(
            child: Text(
              alias.outputModelId,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
                fontWeight: FontWeight.w700,
                fontSize: dense ? 12 : null,
                color: textColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          // Close button — explicitly does NOT activate the alias.
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => _handleDelete(context, ref),
            child: Padding(
              padding: const EdgeInsets.all(4),
              child: Icon(
                Icons.close,
                size: dense ? 14 : 16,
                color: isActive
                    ? context.onAccentSurface.withValues(alpha: 0.95)
                    : colorScheme.onSurface.withValues(alpha: 0.55),
              ),
            ),
          ),
        ],
      ),
      SizedBox(height: dense ? 4 : 6),
      // Row 2: provider icon + provider name
      // (was: model-icon + API-format-icons + provider-name.
      // API-format icons are redundant with the icon column on
      // row 1 and Tresor shows the provider's icon here.)
      // The provider icon is softened so the
      // primary model-id icon on row 1 stays visually dominant.
      Row(
        children: [
          ModelIcon.forDeclared(
            icon: alias.downstreamIcon,
            fallbackName: alias.downstreamName ?? alias.downstreamId,
            size: dense ? 14 : 16,
            opacity: 0.7,
          ),
          SizedBox(width: dense ? 6 : 8),
          Expanded(
            child: Text(
              alias.downstreamName ?? alias.downstreamId,
              style: theme.textTheme.bodySmall?.copyWith(
                fontSize: dense ? 11 : null,
                color: mutedColor,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    ];

    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (!available)
          dense
              // The dense card keeps one height for every node, so the extra
              // text row is replaced by an icon whose tooltip carries the same
              // message the card view spells out.
              ? Tooltip(
                  message: alias.isActive
                      ? context.l10n.aliasCardActiveUnavailable
                      : context.l10n.aliasCardTargetUnavailable,
                  child: Icon(
                    Icons.warning_amber_rounded,
                    size: 14,
                    color: theme.colorScheme.error,
                  ),
                )
              : Text(
                  alias.isActive
                      ? context.l10n.aliasCardActiveUnavailable
                      : context.l10n.aliasCardTargetUnavailable,
                  style: theme.textTheme.labelSmall,
                ),
        ...rows,
      ],
    );

    // The rail is laid out beside the text rather than above it: centring the
    // dot on the card's left edge reads as "this node is selected" without
    // adding a third row, which is what kept the node unnecessarily tall.
    final content = leading == null
        ? text
        : Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              leading!,
              SizedBox(width: dense ? 6 : 8),
              Expanded(child: text),
            ],
          );

    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: available && supportsActivation
            ? () {
                final current = ref.read(downstreamsProvider);
                if (!alias.isActive &&
                    !current.hasError &&
                    current.value?.any(
                          (d) => d.id == alias.downstreamId && d.isEnabled,
                        ) ==
                        true) {
                  feedBack();
                  ref.read(aliasesProvider.notifier).activate(alias.id);
                }
              }
            : null,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: dense
              ? const EdgeInsets.fromLTRB(8, 6, 4, 6)
              : const EdgeInsets.fromLTRB(10, 8, 4, 8),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: borderColor, width: isActive ? 1.5 : 1),
          ),
          child: content,
        ),
      ),
    );
  }
}
