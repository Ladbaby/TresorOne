import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// The wrapping grid the Discover sections show a page of results in, the port
/// of magpie's `.mk-grid` (`repeat(auto-fill, minmax(236px, 1fr))`).
class CatalogGrid extends StatelessWidget {
  final List<Widget> cards;

  /// Magpie's tile floor, in logical pixels.
  final double minTileWidth;

  const CatalogGrid({super.key, required this.cards, this.minTileWidth = 236});

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        const gap = 10.0;
        final width = constraints.maxWidth;
        final cols = ((width + gap) / (minTileWidth + gap)).floor().clamp(1, 6);
        final tile = (width - gap * (cols - 1)) / cols;
        return Wrap(
          spacing: gap,
          runSpacing: gap,
          children: [
            for (final card in cards) SizedBox(width: tile, child: card),
          ],
        );
      },
    );
  }
}

/// What a search engine puts under its results: which page is shown, and the
/// arrows to the ones beside it.
class CatalogPager extends StatelessWidget {
  final int page;
  final int pages;
  final ValueChanged<int> onPage;

  const CatalogPager({
    super.key,
    required this.page,
    required this.pages,
    required this.onPage,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          tooltip: l10n.settingsCatalogPrevPage,
          onPressed: page > 1 ? () => onPage(page - 2) : null,
          icon: const Icon(Icons.chevron_left),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            l10n.settingsCatalogPageOf(page, pages),
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
        IconButton(
          tooltip: l10n.settingsCatalogNextPage,
          onPressed: page < pages ? () => onPage(page) : null,
          icon: const Icon(Icons.chevron_right),
        ),
      ],
    );
  }
}
