import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../providers/window_visible_provider.dart';
import '../utils/number_format.dart';
import 'model_icon.dart';

enum LeaderboardSort { totalTokens, decodeSpeed }

/// One row of a [StatsLeaderboard].
///
/// Deliberately decoupled from `ModelStatsRow` / `ProviderStatsRow` /
/// `IpStatsRow` so one widget can back every Dashboard ranking section without
/// dragging their differing fields along.
class LeaderboardRow {
  final String name;

  /// Model / provider id used to resolve the leading [ModelIcon]. When null the
  /// row leaves the icon slot empty (e.g. client IPs).
  final String? iconId;

  /// [iconId] is a slug a provider recipe declared, so it is resolved verbatim
  /// instead of being guessed at from a name.
  final bool iconDeclared;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final int requestCount;

  /// Cache-hit fraction in [0.0, 1.0], or `null` when the row has no
  /// cache-relevant data. `null` renders an empty ring with an em dash.
  final double? cacheHitRate;
  final double? decodeTokensPerSecond;

  const LeaderboardRow({
    required this.name,
    this.iconId,
    this.iconDeclared = false,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
    this.requestCount = 0,
    this.cacheHitRate,
    this.decodeTokensPerSecond,
  });
}

/// Visual ranking view shared by the Dashboard's "Top Models", "Top Providers"
/// and "Top IPs" sections.
///
/// Each row is a rank + icon + name, with a thin distribution bar sitting
/// directly underneath the name, then the total token count stacked above that
/// row's share of [grandTotal], and finally a ring gauge for the cache-hit rate
/// with its percentage printed inside the ring.
///
/// Bar lengths scale against the largest row (so the #1 row fills the track)
/// while the printed percentage is always the share of [grandTotal] — the bar
/// stays readable when one row dominates, and the number stays honest.
///
/// [headerLabel] and [emptyMessage] are what let one widget serve all three
/// sections. The leading icon column is dropped automatically when no row
/// carries an [LeaderboardRow.iconId], which is how the IP ranking reclaims the
/// width it would otherwise spend on an empty slot.
class StatsLeaderboard extends ConsumerWidget {
  final List<LeaderboardRow> rows;

  /// Sum of tokens across every row, used as the distribution denominator.
  final int grandTotal;

  /// Caption above the name column — "Model", "Provider", "IP". Callers pass
  /// an already-localized label; `null` falls back to the Model caption.
  final String? headerLabel;

  /// Shown instead of rows when [rows] is empty. `null` falls back to the
  /// generic "no data in this range" message.
  final String? emptyMessage;

  final int maxRows;
  final bool showHeader;
  final LeaderboardSort sort;

  const StatsLeaderboard({
    super.key,
    required this.rows,
    required this.grandTotal,
    this.headerLabel,
    this.emptyMessage,
    this.maxRows = 10,
    this.showHeader = true,
    this.sort = LeaderboardSort.totalTokens,
  });

  static const _cardRadius = 12.0;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final decoration = BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(_cardRadius),
    );

    if (rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: decoration,
        child: Center(child: Text(emptyMessage ?? l10n.statsNoData)),
      );
    }

    final ranked = rows.toList();
    if (sort == LeaderboardSort.decodeSpeed) {
      ranked.sort((a, b) {
        final ar = a.decodeTokensPerSecond;
        final br = b.decodeTokensPerSecond;
        final aValid = ar != null && ar.isFinite && ar >= 0;
        final bValid = br != null && br.isFinite && br >= 0;
        if (!aValid) return !bValid ? 0 : 1;
        if (!bValid) return -1;
        return br.compareTo(ar);
      });
    }
    final visible = ranked.take(maxRows).toList(growable: false);
    final hidden = rows.length - visible.length;
    final maxValue = visible.fold<double>(0, (value, row) {
      final candidate = sort == LeaderboardSort.decodeSpeed
          ? row.decodeTokensPerSecond
          : row.totalTokens.toDouble();
      return candidate != null && candidate.isFinite
          ? math.max(value, candidate)
          : value;
    });
    final hasIcon = visible.any((row) => row.iconId != null);
    // Animations are paused while the window is hidden/unfocused, matching the
    // convention the data providers already follow for background work.
    final animate = ref.read(windowActiveProvider);
    final hairline = theme.colorScheme.onSurface.withValues(alpha: 0.07);

    return Container(
      decoration: decoration,
      clipBehavior: Clip.antiAlias,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (showHeader) ...[
            _LeaderboardHeader(
              label: headerLabel ?? l10n.statsHeaderModel,
              hasIcon: hasIcon,
              sort: sort,
            ),
            Divider(height: 1, color: hairline),
          ],
          for (var i = 0; i < visible.length; i++) ...[
            if (i > 0) Divider(height: 1, color: hairline),
            _LeaderboardRow(
              index: i,
              row: visible[i],
              maxTokens: maxValue,
              grandTotal: grandTotal,
              animate: animate,
              hasIcon: hasIcon,
              sort: sort,
            ),
          ],
          if (hidden > 0)
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: Row(
                children: [
                  Text(
                    l10n.statsLeaderboardHiddenRows(hidden),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(
                        alpha: 0.45,
                      ),
                    ),
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Column widths resolved from the available width so the leaderboard never
/// needs a horizontal scroll view (unlike the wide table view).
///
/// Tiers step down from widest to narrowest: the cache header caption, the
/// full "Total Tokens" caption, and finally the rank column drop out so the
/// icon, name, bar, total and ring — the five things the section exists to
/// show — always fit.
class _Metrics {
  final double hPadding;
  final double rankWidth;

  /// Requested glyph size passed to [ModelIcon]. The widget paints it inside a
  /// rounded container that is 4 px wider, and [iconSlotWidth] is that
  /// container's width — the number both header and rows must align on.
  final double iconSize;

  /// Column holding the total token count stacked above the distribution
  /// percentage. Both are right-aligned, so the total sits directly over the
  /// percentage.
  final double statsWidth;

  /// Rightmost column. The ring is right-aligned inside it and the header
  /// caption is right-aligned above it, which keeps the ring flush with the
  /// right edge of the row while still sitting under its caption.
  final double cacheWidth;
  final double ringSize;

  /// Gap between the stats column and the cache column. The narrowest tier
  /// shrinks it: the ring is only 26 px there, and at 1.4x text scale a full
  /// 8 px gap is not enough to keep the ring clear of the percentage beneath
  /// it — the two read as one blob.
  final double ringGap = 8;

  /// Whether the column above the ring is wide enough for a caption at all.
  final bool hasCacheHeader;

  /// Whether that caption fits "Cache Hit" instead of the shortened "Cache".
  final bool fullCacheHeader;

  /// Whether the total column is wide enough for "Total Tokens" instead of the
  /// shortened "Total".
  final bool fullTotalHeader;

  /// Whether a leading icon column exists at all. False for rankings that have
  /// no icon to resolve (client IPs), where the slot would just be dead space.
  final bool hasIcon;

  const _Metrics({
    required this.hPadding,
    required this.rankWidth,
    required this.iconSize,
    required this.statsWidth,
    required this.cacheWidth,
    required this.ringSize,
    required this.hasIcon,
    this.hasCacheHeader = false,
    this.fullCacheHeader = false,
    this.fullTotalHeader = false,
  });

  /// Caption above the ring, or `null` when the column is only as wide as the
  /// ring itself.
  String? cacheHeaderText(AppLocalizations l10n) => !hasCacheHeader
      ? null
      : (fullCacheHeader ? l10n.statsCacheHit : l10n.statsCache);

  static const iconGap = 12.0;

  double get iconSlotWidth => iconSize + 4;

  /// Width reserved before the name — the rank is dropped on the narrowest
  /// tier, and the whole block goes when the section has no icons.
  /// [_RowScaffold] gives the leading block exactly this width, so header and
  /// rows align by construction.
  double get leadingWidth =>
      (rankWidth > 0 ? rankWidth + 8 : 0) +
      (hasIcon ? iconSlotWidth + iconGap : 0);

  static _Metrics forWidth(double width, bool hasIcon) {
    if (width < 300) {
      return _Metrics(
        hPadding: 12,
        rankWidth: 0,
        iconSize: 16,
        statsWidth: 48,
        cacheWidth: 26,
        ringSize: 26,
        hasIcon: hasIcon,
      );
    }
    if (width < 420) {
      return _Metrics(
        hPadding: 14,
        rankWidth: 14,
        iconSize: 18,
        statsWidth: 58,
        cacheWidth: 30,
        ringSize: 30,
        hasIcon: hasIcon,
      );
    }
    if (width < 560) {
      return _Metrics(
        hPadding: 16,
        rankWidth: 16,
        iconSize: 20,
        statsWidth: 68,
        cacheWidth: 52,
        ringSize: 34,
        hasCacheHeader: true,
        hasIcon: hasIcon,
      );
    }
    return _Metrics(
      hPadding: 16,
      rankWidth: 18,
      iconSize: 22,
      statsWidth: 78,
      cacheWidth: 80,
      ringSize: 38,
      hasCacheHeader: true,
      fullCacheHeader: true,
      fullTotalHeader: true,
      hasIcon: hasIcon,
    );
  }
}

/// Shared column scaffold used by both the header and every data row.
///
/// Because both go through the same builder, the header's captions land on
/// exactly the x-offsets the rows use at every width — there is no duplicated
/// [SizedBox] arithmetic that can drift out of sync.
class _RowScaffold extends StatelessWidget {
  final double bottomPadding;

  /// Whether the leading icon column is part of the layout. Passed through so
  /// the header and every row resolve [_Metrics] from identical inputs.
  final bool hasIcon;

  /// Rank + icon block, or `null` to leave the leading column blank (header).
  final Widget? Function(_Metrics metrics)? leading;

  /// Model name / bar block — absorbs whatever width is left over.
  final Widget Function(_Metrics metrics) middle;

  /// Stats column + cache column (totals over percentage, then the ring; or the
  /// matching captions on the header). Built from [metrics] so the widths come
  /// from the same source the scaffold reserves for them.
  final List<Widget> Function(_Metrics metrics) trailing;

  const _RowScaffold({
    this.bottomPadding = 10,
    this.hasIcon = true,
    required this.leading,
    required this.middle,
    required this.trailing,
  });

  static const _topPadding = 10.0;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final metrics = _Metrics.forWidth(
          constraints.maxWidth.isFinite ? constraints.maxWidth : 640.0,
          hasIcon,
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            metrics.hPadding,
            _topPadding,
            metrics.hPadding,
            bottomPadding,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: metrics.leadingWidth,
                child: leading?.call(metrics),
              ),
              Expanded(child: middle(metrics)),
              ...trailing(metrics),
            ],
          ),
        );
      },
    );
  }
}

/// Header captions above the first row.
class _LeaderboardHeader extends StatelessWidget {
  final String label;
  final bool hasIcon;
  final LeaderboardSort sort;

  const _LeaderboardHeader({
    required this.label,
    required this.hasIcon,
    required this.sort,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final style = theme.textTheme.labelSmall?.copyWith(
      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
      fontWeight: FontWeight.w600,
      letterSpacing: 0.4,
    );
    return _RowScaffold(
      bottomPadding: 8,
      hasIcon: hasIcon,
      leading: null,
      middle: (_) => Text(label, style: style),
      trailing: (metrics) => [
        const SizedBox(width: 8),
        SizedBox(
          width: metrics.statsWidth,
          child: _headerCaption(
            sort == LeaderboardSort.decodeSpeed
                ? l10n.statsDecodeSpeed
                : (metrics.fullTotalHeader
                      ? l10n.statsTotalTokens
                      : l10n.statsTotal),
            style,
          ),
        ),
        const SizedBox(width: 8),
        SizedBox(
          width: metrics.cacheWidth,
          child: switch (metrics.cacheHeaderText(l10n)) {
            final caption? => _headerCaption(caption, style),
            null => null,
          },
        ),
      ],
    );
  }

  /// A column caption. Scales down instead of ellipsizing so a large text
  /// scale never turns "Total Tokens" into "Total Tok…".
  Widget _headerCaption(String text, TextStyle? style) {
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerRight,
      child: Text(text, maxLines: 1, style: style),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  final int index;
  final LeaderboardRow row;
  final double maxTokens;
  final int grandTotal;
  final bool animate;
  final bool hasIcon;
  final LeaderboardSort sort;
  const _LeaderboardRow({
    required this.index,
    required this.row,
    required this.maxTokens,
    required this.grandTotal,
    required this.animate,
    required this.hasIcon,
    required this.sort,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = context.accent;
    final cacheColor = theme.colorScheme.tertiary;
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.55);
    final faint = theme.colorScheme.onSurface.withValues(alpha: 0.38);

    final distribution = sort == LeaderboardSort.totalTokens && grandTotal > 0
        ? (row.totalTokens / grandTotal).clamp(0.0, 1.0)
        : 0.0;
    final value = sort == LeaderboardSort.decodeSpeed
        ? row.decodeTokensPerSecond
        : row.totalTokens.toDouble();
    final barFraction = value != null && value.isFinite && maxTokens > 0
        ? (value / maxTokens).clamp(0.0, 1.0)
        : 0.0;
    final rate = row.cacheHitRate?.clamp(0.0, 1.0);

    return Tooltip(
      message:
          '${row.name}\n'
          '${context.l10n.statsLeaderboardRowTooltip(formatCompactTokenCount(row.inputTokens), formatCompactTokenCount(row.outputTokens), formatCompactTokenCount(row.totalTokens), row.requestCount, formatPercent(rate))}',
      child: _RowScaffold(
        hasIcon: hasIcon,
        leading: (metrics) => _leading(theme, faint, metrics),
        middle: (_) => _middle(theme, accent, barFraction),
        trailing: (metrics) => [
          const SizedBox(width: 8),
          SizedBox(
            width: metrics.statsWidth,
            child: _totals(context, theme, distribution, muted, sort),
          ),
          const SizedBox(width: 8),
          // Right-aligned inside its column so the ring stays flush with the
          // right edge of the row, directly under its caption.
          SizedBox(
            width: metrics.cacheWidth,
            child: Align(
              alignment: Alignment.centerRight,
              child: _CacheRing(
                rate: rate,
                size: metrics.ringSize,
                color: cacheColor,
                animate: animate,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _leading(ThemeData theme, Color faint, _Metrics metrics) {
    return Row(
      children: [
        if (metrics.rankWidth > 0) ...[
          SizedBox(
            width: metrics.rankWidth,
            child: Text(
              '${index + 1}',
              style: theme.textTheme.labelSmall?.copyWith(
                color: faint,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          const SizedBox(width: 8),
        ],
        // Only when the section has icons at all — otherwise this slot is dead
        // width the name and bar could have used.
        if (metrics.hasIcon)
          SizedBox(
            width: metrics.iconSlotWidth,
            child: row.iconId == null
                ? null
                : ModelIcon(
                    modelId: row.iconId!,
                    declaredSlug: row.iconDeclared,
                    size: metrics.iconSize,
                  ),
          ),
      ],
    );
  }

  Widget _middle(ThemeData theme, Color accent, double barFraction) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          row.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        // The bar owns the whole remaining width now that the percentage moved
        // out to the stats column.
        _DistributionBar(
          fraction: barFraction,
          accent: accent,
          animate: animate,
        ),
      ],
    );
  }

  /// Total token count stacked directly above the distribution percentage.
  /// Both are right-aligned, so the total reads as sitting "over" the percent.
  Widget _totals(
    BuildContext context,
    ThemeData theme,
    double distribution,
    Color muted,
    LeaderboardSort sort,
  ) {
    if (sort == LeaderboardSort.decodeSpeed) {
      return Text(
        row.decodeTokensPerSecond == null ||
                !row.decodeTokensPerSecond!.isFinite ||
                row.decodeTokensPerSecond! < 0
            ? context.l10n.statsNotAvailable
            : row.decodeTokensPerSecond!.toStringAsFixed(1),
        textAlign: TextAlign.right,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: theme.textTheme.bodyMedium?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          formatCompactTokenCount(row.totalTokens),
          textAlign: TextAlign.right,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _percent(distribution),
          textAlign: TextAlign.right,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          // Material 3's labelSmall carries 0.5 letter-spacing, which is
          // enough to push "99.9%" onto a second line in a narrow column.
          style: theme.textTheme.labelSmall?.copyWith(
            color: muted,
            letterSpacing: 0,
          ),
        ),
      ],
    );
  }

  /// One-decimal percentage without the trailing ".0" for whole values.
  static String _percent(double fraction) {
    final pct = fraction * 100;
    final text = pct.truncateToDouble() == pct
        ? pct.toStringAsFixed(0)
        : pct.toStringAsFixed(1);
    return '$text%';
  }
}

/// Thin rounded bar showing how much of the range's traffic a model carries.
class _DistributionBar extends StatelessWidget {
  final double fraction;
  final Color accent;
  final bool animate;

  const _DistributionBar({
    required this.fraction,
    required this.accent,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      height: 5,
      child: ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: Stack(
          children: [
            Positioned.fill(
              child: Container(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.07),
              ),
            ),
            Positioned.fill(
              child: Align(
                alignment: Alignment.centerLeft,
                child: _AnimatedWidth(
                  fraction: fraction,
                  animate: animate,
                  child: Container(
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(3),
                      gradient: LinearGradient(
                        begin: Alignment.centerLeft,
                        end: Alignment.centerRight,
                        colors: [accent.withValues(alpha: 0.55), accent],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Drives a width factor from 0 to [fraction] once, so rows grow in on first
/// paint instead of snapping.
class _AnimatedWidth extends StatelessWidget {
  final double fraction;
  final bool animate;
  final Widget child;

  const _AnimatedWidth({
    required this.fraction,
    required this.animate,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    if (!animate) {
      return FractionallySizedBox(widthFactor: fraction, child: child);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: fraction),
      duration: const Duration(milliseconds: 450),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) =>
          FractionallySizedBox(widthFactor: value, child: child),
    );
  }
}

/// Ring gauge for a model's cache-hit rate, with the value printed inside the
/// ring. A `null` rate renders an empty track and an em dash.
class _CacheRing extends StatelessWidget {
  final double? rate;
  final double size;
  final Color color;
  final bool animate;

  const _CacheRing({
    required this.rate,
    required this.size,
    required this.color,
    required this.animate,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final fraction = rate ?? 0.0;
    final stroke = size >= 32 ? 4.0 : 3.0;
    final label = rate == null ? '—' : '${(rate! * 100).round()}%';

    Widget ring(double value) => CustomPaint(
      painter: _RingPainter(
        fraction: value,
        trackColor: theme.colorScheme.onSurface.withValues(alpha: 0.12),
        progressColor: color,
        stroke: stroke,
        dim: rate == null,
      ),
      child: SizedBox(width: size, height: size),
    );

    Widget gauge = ring(fraction);
    if (animate) {
      gauge = TweenAnimationBuilder<double>(
        tween: Tween<double>(begin: 0, end: fraction),
        duration: const Duration(milliseconds: 550),
        curve: Curves.easeOutCubic,
        builder: (context, value, _) => ring(value),
      );
    }

    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          gauge,
          // Constrained to the hole and allowed to shrink: at small ring sizes
          // (or large text scale) "100%" is wider than the hole, and a bare
          // Text would spill over the arc.
          SizedBox(
            width: math.max(1, size - 2 * stroke),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: math.max(9, size * 0.29),
                  fontWeight: FontWeight.w700,
                  letterSpacing: 0,
                  color: rate == null
                      ? theme.colorScheme.onSurface.withValues(alpha: 0.4)
                      : theme.colorScheme.onSurface,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RingPainter extends CustomPainter {
  final double fraction;
  final Color trackColor;
  final Color progressColor;
  final double stroke;
  final bool dim;

  const _RingPainter({
    required this.fraction,
    required this.trackColor,
    required this.progressColor,
    required this.stroke,
    required this.dim,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = (math.min(size.width, size.height) - stroke) / 2;
    if (radius <= 0) return;

    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..color = dim ? trackColor.withValues(alpha: 0.55) : trackColor;
    canvas.drawCircle(center, radius, track);

    if (fraction <= 0) return;
    final progress = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = stroke
      ..strokeCap = StrokeCap.round
      ..color = progressColor;
    canvas.drawArc(
      Rect.fromCircle(center: center, radius: radius),
      -math.pi / 2,
      2 * math.pi * fraction.clamp(0.0, 1.0),
      false,
      progress,
    );
  }

  @override
  bool shouldRepaint(_RingPainter oldDelegate) =>
      oldDelegate.fraction != fraction ||
      oldDelegate.trackColor != trackColor ||
      oldDelegate.progressColor != progressColor ||
      oldDelegate.stroke != stroke ||
      oldDelegate.dim != dim;
}
