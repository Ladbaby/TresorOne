import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme.dart';
import '../../l10n/app_localizations.dart';
import '../../l10n/l10n.dart';
import '../../models/usage_stats.dart';
import '../../providers/stats_provider.dart';
import '../../utils/number_format.dart';
import '../../widgets/empty_state.dart';
import '../../widgets/model_icon.dart';
import '../../widgets/token_flow_graph.dart';
import '../../widgets/token_usage_chart.dart';
import '../../widgets/stats_leaderboard.dart';

/// Dashboard tab — aggregated token-usage statistics from the daemon's
/// `GET /api/stats` endpoint.
///
/// Renders a time-range filter, an "Overview" section (token-flow graph or
/// summary cards — graph by default), a "Token Usage" chart (bar or heatmap),
/// a "Top Models" section (leaderboard or table), and table sections for
/// providers and client IPs.
class StatsScreen extends ConsumerStatefulWidget {
  const StatsScreen({super.key});

  @override
  ConsumerState<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends ConsumerState<StatsScreen> {
  /// Custom-range picker state (only used when the "custom" chip is active).
  late DateTime _customFrom;
  late DateTime _customTo;
  String? _rangeDraft;
  bool _heatmap = false;

  /// Which rendering the "Overview" section shows: the token-flow graph (the
  /// default) or the summary card grid.
  _OverviewView _overview = _OverviewView.flow;

  /// Which dimension the flow graph's right-hand column lists.
  FlowRightSide _flowRightSide = FlowRightSide.all;

  /// `false` → leaderboard (icon / distribution bar / cache ring),
  /// `true` → the full numeric table. One flag per ranking section.
  bool _modelsAsTable = false;
  bool _providersAsTable = false;
  bool _ipsAsTable = false;
  LeaderboardSort _modelsSort = LeaderboardSort.totalTokens;
  LeaderboardSort _providersSort = LeaderboardSort.totalTokens;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _customTo = DateTime(now.year, now.month, now.day);
    _customFrom = DateTime(now.year, now.month, now.day - 7);
    // Load on first entry; keepAlive means later tab switches keep the data.
    Future.microtask(() {
      ref.read(statsProvider.notifier).refresh();
    });
  }

  /// The Token Usage plot reported the width it has to fill.
  ///
  /// The provider owns the width from here on, so every later refresh — the
  /// 60-second poll, the app-bar button, a reconnect — asks the daemon for the
  /// same granularity instead of falling back to its per-preset default. That
  /// fallback is what used to make the same range flip between hourly and daily
  /// bars from one refresh to the next.
  void _onChartWidth(double width) {
    // The report arrives during layout; writing provider state from there would
    // rebuild mid-frame.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(statsProvider.notifier).setChartWidth(width);
    });
  }

  @override
  Widget build(BuildContext context) {
    final statsAsync = ref.watch(statsProvider);

    return Scaffold(
      appBar: AppBar(
        title: Text(context.l10n.navDashboard),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            tooltip: context.l10n.actionRefresh,
            onPressed: () => ref.read(statsProvider.notifier).refresh(),
          ),
        ],
      ),
      body: statsAsync.when(
        loading: () => const Center(child: CircularProgressIndicator()),
        error: (e, _) => EmptyState(
          title: context.l10n.statsErrorLoading,
          message: '$e',
          icon: Icons.error_outline,
        ),
        data: (stats) => _buildContent(context, stats),
      ),
    );
  }

  Widget _buildContent(BuildContext context, UsageStats stats) {
    final l10n = context.l10n;
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 80),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _RangeFilterBar(
            activeRange: _rangeDraft ?? ref.read(statsProvider.notifier).range,
            customFrom: _customFrom,
            customTo: _customTo,
            onPreset: (preset) {
              setState(() {
                _rangeDraft = preset;
              });
              if (preset != 'custom') {
                ref.read(statsProvider.notifier).refresh(preset: preset);
              }
            },
            onCustomChanged: (from, to) {
              setState(() {
                _customFrom = from;
                _customTo = to;
              });
            },
            onApplyCustom: () {
              ref
                  .read(statsProvider.notifier)
                  .refresh(from: _customFrom, to: _customTo);
            },
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.statsOverview,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              // Only meaningful while the graph is on screen, so it appears
              // with it rather than sitting over a view it does not affect.
              if (_overview == _OverviewView.flow) ...[
                _FlowDimensionMenu(
                  selected: _flowRightSide,
                  onSelected: (value) => setState(() => _flowRightSide = value),
                ),
                const SizedBox(width: 8),
              ],
              _ViewToggle<_OverviewView>(
                selected: _overview,
                onSelected: (value) => setState(() => _overview = value),
                segments: [
                  ButtonSegment(
                    value: _OverviewView.flow,
                    icon: const Icon(Icons.account_tree_outlined),
                    tooltip: l10n.statsViewTokenFlow,
                  ),
                  ButtonSegment(
                    value: _OverviewView.cards,
                    icon: const Icon(Icons.grid_view),
                    tooltip: l10n.statsViewCards,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          switch (_overview) {
            _OverviewView.flow => TokenFlowGraph(
              stats: stats,
              rightSide: _flowRightSide,
            ),
            _OverviewView.cards => _SummaryCards(stats: stats),
          },
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: Text(
                  l10n.statsTokenUsage,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              _ViewToggle<bool>(
                selected: _heatmap,
                onSelected: (value) => setState(() => _heatmap = value),
                segments: [
                  ButtonSegment(
                    value: false,
                    icon: const Icon(Icons.bar_chart),
                    tooltip: l10n.statsViewBarChart,
                  ),
                  ButtonSegment(
                    value: true,
                    icon: const Icon(Icons.grid_on),
                    tooltip: l10n.statsViewHeatmap,
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          TokenUsageChart(
            series: stats.series,
            bucketSize: stats.bucketSize,
            range: stats.range,
            heatmap: _heatmap,
            onPlotWidth: _onChartWidth,
          ),
          const SizedBox(height: 24),
          _RankingSection(
            title: l10n.statsTopModels,
            asTable: _modelsAsTable,
            onToggle: (value) => setState(() => _modelsAsTable = value),
            sort: _modelsSort,
            onSortChanged: (value) => setState(() => _modelsSort = value),
            headerLabel: l10n.statsHeaderModel,
            emptyMessage: l10n.statsNoModelData,
            grandTotal: stats.grandTotalTokens,
            rows: [
              for (final m in stats.models)
                LeaderboardRow(
                  name: m.model,
                  iconId: m.model,
                  inputTokens: m.inputTokens,
                  outputTokens: m.outputTokens,
                  totalTokens: m.totalTokens,
                  requestCount: m.requestCount,
                  cacheHitRate: m.cacheHitRate,
                  decodeTokensPerSecond: m.decodeTokensPerSecond,
                ),
            ],
          ),
          const SizedBox(height: 24),
          _RankingSection(
            title: l10n.statsTopProviders,
            asTable: _providersAsTable,
            onToggle: (value) => setState(() => _providersAsTable = value),
            sort: _providersSort,
            onSortChanged: (value) => setState(() => _providersSort = value),
            headerLabel: l10n.statsHeaderProvider,
            emptyMessage: l10n.statsNoProviderData,
            grandTotal: stats.providers.fold(0, (s, p) => s + p.totalTokens),
            rows: [
              for (final p in stats.providers)
                LeaderboardRow(
                  name: p.name,
                  // A provider installed from a recipe carries the exact icon
                  // slug it declared; one made by hand has none and its name is
                  // inferred from instead.
                  iconId: p.icon?.isNotEmpty == true ? p.icon : p.name,
                  iconDeclared: p.icon?.isNotEmpty == true,
                  inputTokens: p.inputTokens,
                  outputTokens: p.outputTokens,
                  totalTokens: p.totalTokens,
                  requestCount: p.requestCount,
                  cacheHitRate: p.cacheHitRate,
                  decodeTokensPerSecond: p.decodeTokensPerSecond,
                ),
            ],
          ),
          const SizedBox(height: 24),
          _RankingSection(
            title: l10n.statsTopIps,
            asTable: _ipsAsTable,
            onToggle: (value) => setState(() => _ipsAsTable = value),
            headerLabel: l10n.statsHeaderIp,
            emptyMessage: l10n.statsNoIpData,
            showDecodeSpeed: false,
            grandTotal: stats.ips.fold(0, (s, ip) => s + ip.totalTokens),
            rows: [
              for (final ip in stats.ips)
                LeaderboardRow(
                  name: ip.clientIp,
                  inputTokens: ip.inputTokens,
                  outputTokens: ip.outputTokens,
                  totalTokens: ip.totalTokens,
                  requestCount: ip.requestCount,
                  cacheHitRate: ip.cacheHitRate,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Overview
// ---------------------------------------------------------------------------

/// Rendering modes of the Dashboard's "Overview" section.
enum _OverviewView { flow, cards }

// ---------------------------------------------------------------------------
// Ranking section (leaderboard / table)
// ---------------------------------------------------------------------------

/// One "Top …" ranking section: a heading carrying a leaderboard/table toggle,
/// followed by whichever view is selected.
///
/// Shared by models, providers and IPs so all three get the same control, the
/// same [LeaderboardRow] data shape, and the same fallback table. The IP section
/// passes rows with no `iconId`, which is what tells [StatsLeaderboard] to drop
/// the icon column and give that width back to the name and bar.
class _RankingSection extends StatelessWidget {
  final String title;
  final bool asTable;
  final void Function(bool value) onToggle;
  final LeaderboardSort sort;
  final void Function(LeaderboardSort value)? onSortChanged;
  final List<LeaderboardRow> rows;
  final int grandTotal;
  final String headerLabel;
  final String emptyMessage;

  /// Whether this ranking measures decode speed. Client IPs do not, so the IP
  /// section hides the sort menu and the decode column.
  final bool showDecodeSpeed;

  const _RankingSection({
    required this.title,
    required this.asTable,
    required this.onToggle,
    this.sort = LeaderboardSort.totalTokens,
    this.onSortChanged,
    required this.rows,
    required this.grandTotal,
    required this.headerLabel,
    required this.emptyMessage,
    this.showDecodeSpeed = true,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final sortedRows = rows.toList();
    if (showDecodeSpeed) {
      sortedRows.sort((a, b) {
        if (sort == LeaderboardSort.totalTokens) {
          return b.totalTokens.compareTo(a.totalTokens);
        }
        final ar = a.decodeTokensPerSecond;
        final br = b.decodeTokensPerSecond;
        final aValid = ar != null && ar.isFinite && ar >= 0;
        final bValid = br != null && br.isFinite && br >= 0;
        if (!aValid) return !bValid ? 0 : 1;
        if (!bValid) return -1;
        return br.compareTo(ar);
      });
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                title,
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            if (showDecodeSpeed) ...[
              PopupMenuButton<LeaderboardSort>(
                tooltip: l10n.statsSortTooltip,
                initialValue: sort,
                onSelected: onSortChanged,
                itemBuilder: (context) => [
                  PopupMenuItem(
                    value: LeaderboardSort.totalTokens,
                    child: Row(
                      children: [
                        const Icon(Icons.token_outlined, size: 20),
                        const SizedBox(width: 12),
                        Text(l10n.statsTotalTokens),
                      ],
                    ),
                  ),
                  PopupMenuItem(
                    value: LeaderboardSort.decodeSpeed,
                    child: Row(
                      children: [
                        const Icon(Icons.speed, size: 20),
                        const SizedBox(width: 12),
                        Text(l10n.statsDecodeSpeed),
                      ],
                    ),
                  ),
                ],
                child: IgnorePointer(
                  child: OutlinedButton.icon(
                    onPressed: () {},
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Theme.of(context).colorScheme.onSurface,
                      side: BorderSide(
                        color: Theme.of(context).colorScheme.outline,
                      ),
                    ),
                    icon: const Icon(Icons.sort, size: 18),
                    label: Text(l10n.statsSortTooltip),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            _ViewToggle<bool>(
              selected: asTable,
              onSelected: onToggle,
              segments: [
                ButtonSegment(
                  value: false,
                  icon: const Icon(Icons.leaderboard),
                  tooltip: l10n.statsViewLeaderboard,
                ),
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.table_chart),
                  tooltip: l10n.statsViewTable,
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (asTable)
          _StatsTable(
            headerLabel: headerLabel,
            rows: [
              for (final r in sortedRows)
                _StatsTableRowData(
                  iconId: r.iconId,
                  iconDeclared: r.iconDeclared,
                  name: r.name,
                  requests: r.requestCount,
                  inputTokens: r.inputTokens,
                  outputTokens: r.outputTokens,
                  totalTokens: r.totalTokens,
                  cacheHitRate: r.cacheHitRate,
                  decodeTokensPerSecond: r.decodeTokensPerSecond,
                ),
            ],
            grandTotal: grandTotal,
            emptyMessage: emptyMessage,
            showDecodeSpeed: showDecodeSpeed,
          )
        else
          StatsLeaderboard(
            rows: sortedRows,
            grandTotal: grandTotal,
            headerLabel: headerLabel,
            emptyMessage: emptyMessage,
            sort: sort,
          ),
      ],
    );
  }
}

// ---------------------------------------------------------------------------
// Section view toggle
// ---------------------------------------------------------------------------

/// Icon-only [SegmentedButton] used by the Dashboard section headers to swap a
/// section between two renderings (bar chart / heatmap, leaderboard / table).
///
/// Shared so both sections get the same compact, accent-tinted styling instead
/// of duplicating the [ButtonStyle] block.
class _ViewToggle<T> extends StatelessWidget {
  final T selected;
  final void Function(T value) onSelected;
  final List<ButtonSegment<T>> segments;

  const _ViewToggle({
    required this.selected,
    required this.onSelected,
    required this.segments,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SegmentedButton<T>(
      showSelectedIcon: false,
      style: ButtonStyle(
        visualDensity: VisualDensity.compact,
        backgroundColor: WidgetStateProperty.resolveWith(
          (states) =>
              states.contains(WidgetState.selected) ? context.accent : null,
        ),
        foregroundColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? theme.colorScheme.onPrimary
              : null,
        ),
      ),
      segments: segments,
      selected: {selected},
      onSelectionChanged: (values) => onSelected(values.first),
    );
  }
}

// ---------------------------------------------------------------------------
// Flow dimension menu
// ---------------------------------------------------------------------------

/// Picks which dimension the flow graph's right-hand column lists.
///
/// Styled to match the "Sort" selector in the ranking sections: an outlined
/// button opening a popup menu, so the header row reads consistently.
class _FlowDimensionMenu extends StatelessWidget {
  final FlowRightSide selected;
  final void Function(FlowRightSide value) onSelected;

  const _FlowDimensionMenu({required this.selected, required this.onSelected});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return PopupMenuButton<FlowRightSide>(
      tooltip: l10n.statsFlowRightColumn,
      initialValue: selected,
      onSelected: onSelected,
      itemBuilder: (context) => [
        PopupMenuItem(
          value: FlowRightSide.models,
          child: Row(
            children: [
              const Icon(Icons.memory, size: 20),
              const SizedBox(width: 12),
              Text(l10n.statsFlowModels),
            ],
          ),
        ),
        PopupMenuItem(
          value: FlowRightSide.providers,
          child: Row(
            children: [
              const Icon(Icons.dns_outlined, size: 20),
              const SizedBox(width: 12),
              Text(l10n.statsFlowProviders),
            ],
          ),
        ),
        PopupMenuItem(
          value: FlowRightSide.all,
          child: Row(
            children: [
              const Icon(Icons.call_split, size: 20),
              const SizedBox(width: 12),
              Text(l10n.statsFlowAll),
            ],
          ),
        ),
      ],
      child: IgnorePointer(
        child: OutlinedButton.icon(
          onPressed: () {},
          style: OutlinedButton.styleFrom(
            foregroundColor: theme.colorScheme.onSurface,
            side: BorderSide(color: theme.colorScheme.outline),
          ),
          icon: const Icon(Icons.account_tree_outlined, size: 18),
          label: Text(switch (selected) {
            FlowRightSide.models => l10n.statsFlowModels,
            FlowRightSide.providers => l10n.statsFlowProviders,
            FlowRightSide.all => l10n.statsFlowAll,
          }),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Range filter bar
// ---------------------------------------------------------------------------

class _RangeFilterBar extends StatefulWidget {
  final String activeRange;
  final DateTime customFrom;
  final DateTime customTo;
  final void Function(String preset) onPreset;
  final void Function(DateTime from, DateTime to) onCustomChanged;
  final VoidCallback onApplyCustom;

  const _RangeFilterBar({
    required this.activeRange,
    required this.customFrom,
    required this.customTo,
    required this.onPreset,
    required this.onCustomChanged,
    required this.onApplyCustom,
  });

  @override
  State<_RangeFilterBar> createState() => _RangeFilterBarState();
}

class _RangeFilterBarState extends State<_RangeFilterBar> {
  /// Wire preset values paired with the label the chip renders. The values are
  /// sent to the daemon verbatim; only the labels are localized.
  static const _presetValues = [
    'last_7_days',
    'today',
    'last_30_days',
    'last_365_days',
    'custom',
  ];

  static String _presetLabel(AppLocalizations l10n, String value) =>
      switch (value) {
        'last_7_days' => l10n.statsRange7d,
        'today' => l10n.statsRangeToday,
        'last_30_days' => l10n.statsRange30d,
        'last_365_days' => l10n.statsRange1y,
        _ => l10n.statsRangeCustom,
      };

  Future<void> _pickDate(bool isFrom) async {
    final now = DateTime.now();
    final picked = await showDatePicker(
      context: context,
      initialDate: isFrom ? widget.customFrom : widget.customTo,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 1),
    );
    if (picked == null) return;
    final from = isFrom ? picked : widget.customFrom;
    final to = isFrom ? widget.customTo : picked;
    widget.onCustomChanged(from, to);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              for (final value in _presetValues)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(_presetLabel(l10n, value)),
                    selected: widget.activeRange == value,
                    selectedColor: context.accent,
                    checkmarkColor: theme.colorScheme.onPrimary,
                    labelStyle: TextStyle(
                      color: widget.activeRange == value
                          ? theme.colorScheme.onPrimary
                          : theme.colorScheme.onSurface,
                    ),
                    onSelected: (_) => widget.onPreset(value),
                  ),
                ),
            ],
          ),
        ),
        if (widget.activeRange == 'custom') ...[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              _DateButton(
                label: _fmtDate(widget.customFrom),
                onTap: () => _pickDate(true),
              ),
              Text('—', style: theme.textTheme.bodyMedium),
              _DateButton(
                label: _fmtDate(widget.customTo),
                onTap: () => _pickDate(false),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: context.accent,
                  foregroundColor: theme.colorScheme.onPrimary,
                ),
                onPressed: widget.onApplyCustom,
                child: Text(l10n.statsApply),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _DateButton extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _DateButton({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SizedBox(
      width: 132,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            border: Border.all(color: theme.colorScheme.outlineVariant),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.calendar_today_outlined,
                size: 16,
                color: theme.colorScheme.onSurface.withValues(alpha: 0.6),
              ),
              const SizedBox(width: 6),
              Flexible(
                child: Text(
                  label,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

String _fmtDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-'
    '${d.day.toString().padLeft(2, '0')}';

// ---------------------------------------------------------------------------
// Summary cards
// ---------------------------------------------------------------------------

class _SummaryCards extends StatelessWidget {
  final UsageStats stats;

  const _SummaryCards({required this.stats});

  @override
  Widget build(BuildContext context) {
    final total = stats.total;
    final topProvider = stats.providers.isNotEmpty
        ? stats.providers.first
        : null;
    final topModel = stats.models.isNotEmpty ? stats.models.first : null;
    final topIp = stats.ips.isNotEmpty ? stats.ips.first : null;
    final showCache = stats.capturePayloads;
    final l10n = context.l10n;
    String topSubtitle(int tokens, int requests) =>
        l10n.statsCardTopSubtitle(formatCompactTokenCount(tokens), requests);

    final cards = <_StatCardData>[
      _StatCardData(
        title: l10n.statsCardTotalTokens,
        value: formatCompactTokenCount(total.totalTokens),
        subtitle: l10n.statsCardInOut(
          formatCompactTokenCount(total.inputTokens),
          formatCompactTokenCount(total.outputTokens),
        ),
      ),
      _StatCardData(
        title: l10n.statsCardCacheHitRate,
        value: showCache
            ? formatPercent(total.cacheHitRate)
            : l10n.statsNotAvailable,
        subtitle: showCache
            ? (total.cacheHitRate != null
                  ? l10n.statsCardCacheHelping
                  : l10n.statsCardNoCacheData)
            : l10n.statsCardCaptureOff,
      ),
      _StatCardData(
        title: l10n.statsCardRequests,
        value: formatCompactTokenCount(total.requests),
        subtitle: null,
      ),
      if (topProvider != null)
        _StatCardData(
          title: l10n.statsCardTopProvider,
          name: topProvider.name,
          iconId: topProvider.icon?.isNotEmpty == true
              ? topProvider.icon
              : topProvider.name,
          iconDeclared: topProvider.icon?.isNotEmpty == true,
          subtitle: topSubtitle(
            topProvider.totalTokens,
            topProvider.requestCount,
          ),
        ),
      if (topModel != null)
        _StatCardData(
          title: l10n.statsCardTopModel,
          name: topModel.model,
          iconId: topModel.model,
          subtitle: topSubtitle(topModel.totalTokens, topModel.requestCount),
        ),
      if (topIp != null)
        _StatCardData(
          title: l10n.statsCardTopIp,
          name: topIp.clientIp,
          iconId: null,
          subtitle: topSubtitle(topIp.totalTokens, topIp.requestCount),
        ),
    ];

    // Responsive grid: uniform card size, columns adapt to available width
    // (same approach as the Providers model-chip grid).
    return LayoutBuilder(
      builder: (context, constraints) {
        const minCardWidth = 260.0;
        const spacing = 12.0;
        final available = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : minCardWidth;
        final columns = (available / (minCardWidth + spacing)).floor().clamp(
          1,
          5,
        );
        final cardWidth = (available - spacing * (columns - 1)) / columns;

        final rows = <List<_StatCardData>>[];
        var current = <_StatCardData>[];
        for (final c in cards) {
          current.add(c);
          if (current.length == columns) {
            rows.add(List.unmodifiable(current));
            current = <_StatCardData>[];
          }
        }
        if (current.isNotEmpty) rows.add(List.unmodifiable(current));

        final children = <Widget>[];
        for (var i = 0; i < rows.length; i++) {
          if (i > 0) children.add(SizedBox(height: spacing));
          final row = rows[i];
          final rowChildren = <Widget>[];
          for (var j = 0; j < row.length; j++) {
            if (j > 0) rowChildren.add(SizedBox(width: spacing));
            rowChildren.add(
              SizedBox(
                width: cardWidth,
                child: _StatCard(data: row[j]),
              ),
            );
          }
          if (row.length < columns) rowChildren.add(const Spacer());
          children.add(Row(children: rowChildren));
        }

        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: children,
        );
      },
    );
  }
}

class _StatCardData {
  final String title;
  final String? value;
  final String? name;
  final String? iconId;

  /// [iconId] is a declared provider icon slug, so it is resolved verbatim.
  final bool iconDeclared;
  final String? subtitle;

  const _StatCardData({
    required this.title,
    this.value,
    this.name,
    this.iconId,
    this.iconDeclared = false,
    this.subtitle,
  });
}

class _StatCard extends StatelessWidget {
  final _StatCardData data;

  const _StatCard({required this.data});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final d = data;

    Widget value;
    if (d.name != null) {
      value = Row(
        children: [
          if (d.iconId != null) ...[
            ModelIcon(
              modelId: d.iconId!,
              declaredSlug: d.iconDeclared,
              size: 20,
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Text(
              d.name!,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      );
    } else {
      value = Text(
        d.value ?? '',
        style: theme.textTheme.headlineSmall?.copyWith(
          fontWeight: FontWeight.w600,
        ),
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      );
    }

    return Container(
      height: 128,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: theme.colorScheme.surfaceContainerHighest.withValues(
          alpha: 0.15,
        ),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.surfaceContainerHighest.withValues(
            alpha: 0.3,
          ),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            d.title,
            style: theme.textTheme.labelSmall?.copyWith(
              color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 8),
          value,
          if (d.subtitle != null) ...[
            const Spacer(),
            Text(
              d.subtitle!,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Stats tables (Top Models / Top Providers)
// ---------------------------------------------------------------------------

/// One data row for a stats table. Both the models and providers tables share
/// the same columns; only the leading label differs ("Model" vs "Provider").
class _StatsTableRowData {
  final String? iconId;

  /// [iconId] is a declared provider icon slug, so it is resolved verbatim.
  final bool iconDeclared;
  final String name;
  final int requests;
  final int inputTokens;
  final int outputTokens;
  final int totalTokens;
  final double? cacheHitRate;
  final double? decodeTokensPerSecond;

  const _StatsTableRowData({
    this.iconId,
    this.iconDeclared = false,
    required this.name,
    required this.requests,
    required this.inputTokens,
    required this.outputTokens,
    required this.totalTokens,
    this.cacheHitRate,
    this.decodeTokensPerSecond,
  });
}

/// A full-width stats table. Spreads to the available width, and only scrolls
/// horizontally on very narrow screens (below [minWidth]).
class _StatsTable extends StatelessWidget {
  final String headerLabel;
  final List<_StatsTableRowData> rows;
  final int grandTotal;
  final String emptyMessage;

  /// Whether the table carries the decode-speed column. Client IPs have no
  /// decode measurement, so the column is dropped for that ranking.
  final bool showDecodeSpeed;

  const _StatsTable({
    required this.headerLabel,
    required this.rows,
    required this.grandTotal,
    required this.emptyMessage,
    this.showDecodeSpeed = true,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final decoration = BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
    );

    if (rows.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: decoration,
        child: Center(child: Text(emptyMessage)),
      );
    }

    return Container(
      decoration: decoration,
      // Measure the available width HERE, outside the scroll view. A
      // LayoutBuilder nested inside a horizontal SingleChildScrollView is
      // given an unbounded width and cannot know the viewport size, so the
      // content would collapse to the minimum width while the frame fills the
      // panel.
      child: LayoutBuilder(
        builder: (context, constraints) {
          const minWidth = 640.0;
          final width = constraints.maxWidth.isFinite
              ? math.max(minWidth, constraints.maxWidth)
              : minWidth;
          return SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SizedBox(
              width: width,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  _StatsTableRow(
                    isHeader: true,
                    cells: [
                      _Cell(headerLabel, align: TextAlign.left),
                      _Cell(l10n.statsTotalTokens, align: TextAlign.right),
                      _Cell(l10n.statsInputTokens, align: TextAlign.right),
                      _Cell(l10n.statsOutputTokens, align: TextAlign.right),
                      if (showDecodeSpeed)
                        _Cell(l10n.statsDecodeSpeed, align: TextAlign.right),
                      _Cell(l10n.statsCacheHitRate, align: TextAlign.right),
                      _Cell(l10n.statsRequests, align: TextAlign.right),
                      _Cell(l10n.statsDistribution, align: TextAlign.right),
                    ],
                  ),
                  for (final r in rows)
                    _StatsTableRow(
                      cells: [
                        _Cell(
                          '',
                          align: TextAlign.left,
                          widget: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (r.iconId != null) ...[
                                ModelIcon(
                                  modelId: r.iconId!,
                                  declaredSlug: r.iconDeclared,
                                  size: 16,
                                ),
                                const SizedBox(width: 8),
                              ],
                              Flexible(
                                child: Text(
                                  r.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                        _Cell(
                          formatCompactTokenCount(r.totalTokens),
                          align: TextAlign.right,
                        ),
                        _Cell(
                          formatCompactTokenCount(r.inputTokens),
                          align: TextAlign.right,
                        ),
                        _Cell(
                          formatCompactTokenCount(r.outputTokens),
                          align: TextAlign.right,
                        ),
                        if (showDecodeSpeed)
                          _Cell(
                            r.decodeTokensPerSecond == null ||
                                    !r.decodeTokensPerSecond!.isFinite ||
                                    r.decodeTokensPerSecond! < 0
                                ? l10n.statsNotAvailable
                                : r.decodeTokensPerSecond!.toStringAsFixed(1),
                            align: TextAlign.right,
                          ),
                        _Cell(
                          formatPercent(r.cacheHitRate),
                          align: TextAlign.right,
                        ),
                        _Cell(
                          formatCompactTokenCount(r.requests),
                          align: TextAlign.right,
                        ),
                        _Cell(
                          grandTotal > 0
                              ? '${(r.totalTokens / grandTotal * 100).toStringAsFixed(1)}%'
                              : '0.0%',
                          align: TextAlign.right,
                        ),
                      ],
                    ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }
}

class _Cell {
  final String text;
  final TextAlign align;
  final Widget? widget;

  _Cell(this.text, {required this.align, this.widget});
}

class _StatsTableRow extends StatelessWidget {
  final bool isHeader;
  final List<_Cell> cells;

  const _StatsTableRow({this.isHeader = false, required this.cells});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = isHeader
        ? theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            fontWeight: FontWeight.w600,
            letterSpacing: 0.4,
          )
        : theme.textTheme.bodyMedium;

    return Container(
      color: isHeader
          ? theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.2)
          : null,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < cells.length; i++)
            Expanded(
              flex: i == 0 ? 6 : 2,
              child:
                  cells[i].widget ??
                  Text(
                    cells[i].text,
                    style: style,
                    textAlign: cells[i].align,
                    overflow: TextOverflow.ellipsis,
                  ),
            ),
        ],
      ),
    );
  }
}
