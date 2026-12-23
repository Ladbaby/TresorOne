import 'package:flutter/material.dart';

import '../core/fonts.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../models/alias_template.dart';
import 'alias_template_labels.dart';

/// The suggestion card the empty Aliases tab shows: three alias templates made
/// of the user's own models, added in a click.
///
/// The port of magpie's `templateCards` (`plugins/routing/client.js`), which
/// sits above the group list while the user has no groups of their own. Each
/// card names what the template does, the models it would use in order, and
/// offers **Add** (create the group as it stands) and **Edit first** (open the
/// alias form filled in with the same picks). A template the user's models
/// can't make is dimmed and says what is missing instead of offering buttons.
class AliasTemplateCard extends StatelessWidget {
  final AliasTemplate template;

  /// Creates the group as it stands.
  final VoidCallback? onAdd;

  /// Opens the alias form pre-filled with the template's picks.
  final VoidCallback? onEdit;

  /// True while a create from a template is in flight, which disables both
  /// buttons so a double tap cannot create the group twice.
  final bool busy;

  const AliasTemplateCard({
    super.key,
    required this.template,
    this.onAdd,
    this.onEdit,
    this.busy = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final available = template.available;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: theme.colorScheme.outline.withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  aliasTemplateName(l10n, template.kind),
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: available
                        ? theme.colorScheme.onSurface
                        : theme.colorScheme.onSurface.withValues(alpha: 0.65),
                  ),
                ),
              ),
              if (available) ...[
                const SizedBox(width: 8),
                _ProviderStack(
                  providers: template.picks.map((p) => p.providerName).toSet(),
                ),
              ],
            ],
          ),
          const SizedBox(height: 4),
          Text(
            aliasTemplateDescription(l10n, template.kind),
            style: theme.textTheme.bodySmall?.copyWith(
              color: muted,
              height: 1.4,
            ),
          ),
          const SizedBox(height: 6),
          if (available) ...[
            Text(
              template.picks.map((p) => p.modelId).join(' → '),
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: monoFontFamily,
                fontFamilyFallback: kMonoFontFamilyFallback,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.75),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 8),
            // Pushed to the card's bottom so the buttons of two cards on the
            // same row line up even when one description wraps further.
            Spacer(),
            // A `Wrap` rather than a `Row`: a narrow card (the grid floor is
            // 220 px) can't hold both buttons plus their padding, and the
            // template's own name is the only thing worth spending width on.
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton(
                  onPressed: busy ? null : onAdd,
                  style: FilledButton.styleFrom(
                    backgroundColor: context.accent,
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 14),
                    minimumSize: const Size(0, 34),
                  ),
                  child: Text(l10n.widgetAdd),
                ),
                TextButton(
                  onPressed: busy ? null : onEdit,
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    minimumSize: const Size(0, 34),
                  ),
                  child: Text(l10n.aliasTemplateEditFirst),
                ),
              ],
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                aliasTemplateNeedMessage(l10n, template),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurface.withValues(alpha: 0.45),
                  height: 1.4,
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// The suggestion card: a heading and the three templates side by side, the
/// same card the Routing page of magpie's web UI shows.
class AliasTemplateSuggestion extends StatelessWidget {
  final List<AliasTemplate> templates;
  final ValueChanged<AliasTemplate>? onAdd;
  final ValueChanged<AliasTemplate>? onEdit;
  final bool busy;

  const AliasTemplateSuggestion({
    super.key,
    required this.templates,
    this.onAdd,
    this.onEdit,
    this.busy = false,
  });

  /// The grid's tile floor, in logical pixels — magpie's
  /// `repeat(auto-fill, minmax(200px, 1fr))`.
  static const double _minTileWidth = 220;
  static const double _gap = 10;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            l10n.aliasTemplateIntro,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
            ),
          ),
          const SizedBox(height: 10),
          LayoutBuilder(
            builder: (context, constraints) {
              final width = constraints.maxWidth;
              final cols = ((width + _gap) / (_minTileWidth + _gap))
                  .floor()
                  .clamp(1, 3);
              // One `Row` per line with stretched children, so the cards on a
              // line share a height the way a CSS grid's row does — a `Wrap`
              // would leave the shorter cards floating.
              final rows = <Widget>[];
              for (var start = 0; start < templates.length; start += cols) {
                final slice = templates.skip(start).take(cols).toList();
                rows.add(
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        for (var i = 0; i < slice.length; i++) ...[
                          if (i > 0) const SizedBox(width: _gap),
                          Expanded(
                            child: AliasTemplateCard(
                              key: ValueKey(
                                'alias-template-${slice[i].kind.name}',
                              ),
                              template: slice[i],
                              busy: busy,
                              onAdd: onAdd == null
                                  ? null
                                  : () => onAdd!(slice[i]),
                              onEdit: onEdit == null
                                  ? null
                                  : () => onEdit!(slice[i]),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                );
                if (start + cols < templates.length) {
                  rows.add(const SizedBox(height: _gap));
                }
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: rows,
              );
            },
          ),
        ],
      ),
    );
  }
}

/// The providers a template would use, drawn as a small overlapping stack so a
/// card says at a glance whether it spans several vendors.
class _ProviderStack extends StatelessWidget {
  final Iterable<String> providers;

  const _ProviderStack({required this.providers});

  @override
  Widget build(BuildContext context) {
    final names = providers.take(3).toList();
    if (names.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    return SizedBox(
      width: 18.0 + (names.length - 1) * 12.0,
      height: 18,
      child: Stack(
        children: [
          for (var i = 0; i < names.length; i++)
            Positioned(
              left: i * 12.0,
              child: Tooltip(
                message: names[i],
                child: Container(
                  width: 18,
                  height: 18,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: context.accentSurface,
                    border: Border.all(color: theme.colorScheme.surface),
                  ),
                  child: Text(
                    names[i].characters.first.toUpperCase(),
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9,
                      fontWeight: FontWeight.w700,
                      color: context.onAccentSurface,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
