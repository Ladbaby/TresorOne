import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/constants.dart';
import '../core/theme.dart';
import '../l10n/app_localizations.dart';
import '../l10n/l10n.dart';
import '../models/usage_stats.dart';
import '../providers/window_visible_provider.dart';
import '../utils/number_format.dart';
import 'model_icon.dart';

/// What the graph puts between the client IPs and the right-hand column.
///
/// The left column is always the client IPs and the right column is always the
/// final destination; this picks whether the providers those requests were
/// routed through appear as a stage of their own.
enum FlowRightSide {
  /// IPs → hub → models. The provider hop is collapsed into the hub.
  models,

  /// IPs → hub → providers.
  providers,

  /// IPs → hub → providers → models, the full routing chain.
  all,
}

/// Sankey-style overview of where the range's traffic comes from and where it
/// goes.
///
/// Left column: the client IPs that called the gateway. Middle: the TresorOne
/// hub. Right: what the traffic reached — the models, the downstream providers,
/// or (in [FlowRightSide.all]) both, as a two-stage provider → model fan that
/// reuses the same hub-and-ribbon machinery.
///
/// Each node gets a ribbon whose thickness is proportional to its token share —
/// the "power usage" reading, i.e. it answers "who is spending tokens, and on
/// what" in one glance.
///
/// The daemon aggregates IPs independently of the provider/model breakdown, so
/// the inbound side is not request-paired with the outbound side. The provider
/// and model rows *are* paired though (each is a per-`downstream_id` aggregate),
/// so the provider → model links in [FlowRightSide.all] are exact.
class TokenFlowGraph extends ConsumerWidget {
  final UsageStats stats;

  /// Which stages appear to the right of the hub. See [FlowRightSide].
  final FlowRightSide rightSide;

  /// How many nodes each side shows before the rest are folded into "Other".
  final int maxNodes;

  const TokenFlowGraph({
    super.key,
    required this.stats,
    this.rightSide = FlowRightSide.all,
    this.maxNodes = 5,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final l10n = context.l10n;
    final decoration = BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
    );

    final left = _aggregate(l10n, [
      for (final ip in stats.ips)
        _FlowNode(
          label: ip.clientIp,
          tokens: ip.totalTokens,
          requests: ip.requestCount,
        ),
    ]);

    // The full chain keeps providers and models as separate stages; the other
    // modes collapse them into the single outbound column.
    final chain = rightSide == FlowRightSide.all
        ? _providerModelChain(l10n)
        : null;
    // Providers and models, in one link inventory for the chain or as a flat
    // node list for the two-stage views.
    final right = chain != null
        ? chain.models
        : _aggregate(l10n, [
            for (final node in switch (rightSide) {
              FlowRightSide.models => [
                for (final m in stats.models)
                  _FlowNode(
                    label: m.model,
                    iconId: m.model,
                    tokens: m.totalTokens,
                    requests: m.requestCount,
                  ),
              ],
              FlowRightSide.providers => [
                for (final p in stats.providers)
                  _FlowNode(
                    label: p.name,
                    // A provider installed from a recipe names its icon slug
                    // exactly; one made by hand is inferred from its name.
                    iconId: p.icon?.isNotEmpty == true ? p.icon : p.name,
                    iconDeclared: p.icon?.isNotEmpty == true,
                    tokens: p.totalTokens,
                    requests: p.requestCount,
                  ),
              ],
              // Handled by the chain branch above; listed so the switch is
              // exhaustive.
              FlowRightSide.all => const <_FlowNode>[],
            })
              node,
          ]);

    if (left.isEmpty && right.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: decoration,
        child: Center(
          child: Text(
            l10n.statsFlowNoTraffic,
            style: theme.textTheme.bodyMedium,
          ),
        ),
      );
    }

    // Animations are paused while the window is hidden/unfocused, matching the
    // convention the rest of the Dashboard follows.
    final animate = ref.read(windowActiveProvider);
    // One slot per node, never tighter than a label so captions cannot collide.
    //
    // Counted over every stage the graph can draw, not just the ones this view
    // happens to show. The canvas height feeds the hub's size, so letting it
    // depend on the selected view would make the gateway jump between modes.
    final rows = math.max(
      left.length,
      math.max(
        _keptCount(stats.models.length),
        _keptCount(stats.providers.length),
      ),
    );
    final height = math.max(200.0, rows * 50.0);
    // The hub's bar is sized from the IPs and the models in every view, so the
    // gateway node keeps one height no matter which mode is selected. Sizing it
    // from whatever column the current view happens to show makes it jump
    // between models, providers and the chain.
    final sizingRight = _layoutBands([
      for (final m in _aggregate(l10n, [
        for (final m in stats.models)
          _FlowNode(
            label: m.model,
            iconId: m.model,
            tokens: m.totalTokens,
            requests: m.requestCount,
          ),
      ]))
        m.tokens,
    ], height);
    // Columns keep their own proportional layout. A band's thickness is its
    // token share, so this is the reading that matters.
    //
    // Only the HUB is a bar: the gateway is one node all traffic converges into
    // and fans out of, so that is the single place a hop changes height. The
    // provider → model hop joins two ordinary columns and therefore has no taper
    // at all. Fitting every column to the trunk instead flattens the whole chart
    // into equal slabs.
    final leftBands = _layoutBands([for (final n in left) n.tokens], height);
    final rightBands = _layoutBands([for (final n in right) n.tokens], height);
    final trunk = _FlowPainter.trunkHeight(leftBands, sizingRight, height);
    // The provider stage sits slightly inset from the model column, so the
    // traffic visibly gathers there before fanning out into the models: it is a
    // waypoint on the route, not another full-height column.
    //
    // Scale by the column's *visible span*, not the sum of its band thicknesses:
    // the gaps between bands are part of the height the eye measures, so scaling
    // the sum alone makes the column come out well under the intended ratio.
    //
    // This is deliberately its own height rather than the hub's trunk. The hub's
    // bar is short — it is sized from the traffic, not from a column — so reusing
    // it here made the provider stage collapse well below the waypoint it is
    // supposed to be.
    final providerBands = chain == null
        ? const <_Band>[]
        : _FlowPainter.debugTrunk(
            _layoutBands([for (final n in chain.providers) n.tokens], height),
            height / 2,
            _FlowPainter.spanOf(rightBands) * _providerColumnScale,
          );

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 14, 12, 14),
      decoration: decoration,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth.isFinite
              ? constraints.maxWidth
              : 720.0;
          // Labels take a bounded share of the width, but never so much that
          // the flow itself is squeezed into a sliver on a phone. Long IPs and
          // names ellipsize (their full text is in the tooltip) rather than
          // eating the ribbons' space. The chain view has a label column per
          // stage, so its share is tighter.
          const minCenterWidth = 150.0;
          final labelColumns = chain == null ? 2 : 3;
          final labelWidth =
              ((width - _labelGap * (labelColumns - 1) - minCenterWidth) /
                      labelColumns)
                  .clamp(76.0, 168.0);
          final hubRadius = math.min(28.0, math.max(16.0, width * 0.09));
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: height,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: labelWidth,
                      child: _labels(
                        context,
                        left,
                        leftBands,
                        height,
                        true,
                        countFirst: true,
                      ),
                    ),
                    const SizedBox(width: _labelGap),
                    Expanded(
                      child: chain == null
                          ? _hubSegment(
                              context,
                              theme,
                              animate,
                              left: left,
                              right: right,
                              leftBands: leftBands,
                              rightBands: rightBands,
                              height: height,
                              hubRadius: hubRadius,
                              phases: 2,
                              showTotal: true,
                              trunk: trunk,
                            )
                          : _chainSegment(
                              context,
                              theme,
                              animate,
                              left: left,
                              leftBands: leftBands,
                              chain: chain,
                              providerBands: providerBands,
                              modelBands: rightBands,
                              height: height,
                              hubRadius: hubRadius,
                              trunk: trunk,
                            ),
                    ),
                    const SizedBox(width: _labelGap),
                    SizedBox(
                      width: labelWidth,
                      child: _labels(context, right, rightBands, height, false),
                    ),
                  ],
                ),
              ),
              // Name the stages under their own columns, so the flow reads
              // left-to-right without a legend. The caption shares the column's
              // box so it lands on the column it names, not near it.
              const SizedBox(height: 10),
              Row(
                children: [
                  SizedBox(
                    width: labelWidth,
                    child: _stageCaption(
                      context,
                      l10n.statsFlowClients,
                      align: TextAlign.right,
                    ),
                  ),
                  const SizedBox(width: _labelGap),
                  Expanded(
                    child: SizedBox(
                      height: _captionHeight,
                      child: _stageCaptions(context, chain != null),
                    ),
                  ),
                  const SizedBox(width: _labelGap),
                  SizedBox(
                    width: labelWidth,
                    child: _stageCaption(
                      context,
                      l10n.statsFlowModels,
                      align: TextAlign.left,
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
  }

  /// The hub's hover text: the product name above the range's totals.
  String _hubTooltip(BuildContext context, AppLocalizations l10n) =>
      'TresorOne\n'
      '${l10n.statsFlowTotals(formatCompactTokenCount(stats.total.totalTokens), formatCompactTokenCount(stats.total.requests))}';

  /// One stage name, aligned to the edge of its column that faces the flow.
  ///
  /// The outer captions sit against the ribbons they name — "Clients" hard
  /// right, "Models" hard left — so the pair frames the flow instead of
  /// floating somewhere inside their boxes.
  Widget _stageCaption(
    BuildContext context,
    String text, {
    TextAlign align = TextAlign.center,
  }) {
    final theme = Theme.of(context);
    return Text(
      text,
      textAlign: align,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
        letterSpacing: 0.4,
      ),
    );
  }

  /// The stage names for the middle of the graph.
  ///
  /// Positioned at the same fractions the flow uses for its nodes — the hub
  /// sits at half the segment in the flat views and at a third of it in the
  /// chain — so each caption lands under the column it names. `Align` cannot do
  /// this: its fractional alignment also accounts for the child's own width,
  /// which slides the caption away from the node it belongs to.
  Widget _stageCaptions(BuildContext context, bool chain) {
    const captionWidth = 88.0;
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        // Half the space between two adjacent captions, so on a narrow graph
        // they share the width instead of running into each other.
        final maxWidth = chain
            ? math.min(captionWidth, width / 3 - 4)
            : math.min(captionWidth, width / 2 - 4);
        Widget at(double fraction, String text) => Positioned(
          left: width * fraction - maxWidth / 2,
          width: maxWidth,
          child: _stageCaption(context, text),
        );
        return Stack(
          clipBehavior: Clip.none,
          children: [
            // The hub caption is the product name, which is never translated.
            at(chain ? 1 / 3 : 0.5, 'TresorOne'),
            if (chain) at(2 / 3, context.l10n.statsFlowProviders),
          ],
        );
      },
    );
  }

  Widget _hubSegment(
    BuildContext context,
    ThemeData theme,
    bool animate, {
    required List<_FlowNode> left,
    required List<_FlowNode> right,
    required List<_Band> leftBands,
    required List<_Band> rightBands,
    required double height,
    required double hubRadius,
    required int phases,
    required bool showTotal,
    required double trunk,

    /// Whether a later stage continues the outbound ramp.
    bool rampContinues = false,
  }) {
    return LayoutBuilder(
      builder: (context, inner) {
        final centerWidth = inner.maxWidth.isFinite ? inner.maxWidth : 280.0;
        final hubX = centerWidth / 2;
        final hubY = height / 2;
        return Stack(
          children: [
            Positioned.fill(
              child: _animated(
                animate,
                left,
                right,
                (progress) => CustomPaint(
                  painter: _FlowPainter(
                    left: leftBands,
                    right: rightBands,
                    hubRadius: hubRadius,
                    // Inbound traffic is drawn as ink and outbound as the
                    // accent, so whose traffic it is reads at a glance without a
                    // legend. These are fully opaque: the painter applies the
                    // per-side opacity ramp along each strand, so the flow
                    // tightens into the hub and relaxes back out of it.
                    leftStrandColor: theme.colorScheme.onSurface,
                    rightStrandColor: context.accent,
                    stateColor: context.accent,
                    guideColor: theme.colorScheme.onSurface.withValues(
                      alpha: 0.14,
                    ),
                    phases: phases,
                    rampContinues: rampContinues,
                    trunk: trunk,
                    progress: progress,
                  ),
                ),
              ),
            ),
            Positioned(
              left: hubX - hubRadius,
              top: hubY - hubRadius,
              width: hubRadius * 2,
              height: hubRadius * 2,
              child: _Hub(
                radius: hubRadius,
                tooltip: _hubTooltip(context, context.l10n),
              ),
            ),
            if (showTotal)
              // The single figure the whole graph adds up to, hung just under
              // the solid state bar. That bar is the node the inbound traffic
              // lands on, so the total reads as its label rather than as a
              // caption floating below the dashed axis.
              Positioned(
                left: hubX - _totalCaptionWidth / 2,
                width: _totalCaptionWidth,
                top: math.min(
                  hubY +
                      _FlowPainter.trunkHeight(leftBands, rightBands, height) /
                          2 +
                      6,
                  height - _totalCaptionHeight,
                ),
                child: IgnorePointer(
                  child: SizedBox(
                    height: _totalCaptionHeight,
                    child: Text(
                      formatCompactTokenCount(stats.total.totalTokens),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  /// The full routing chain, `IPs → hub → providers → models`, drawn in one
  /// coordinate space so all three hops share a timeline and a scale.
  ///
  /// The provider stage is overlaid on the flow the same way the hub's mark is:
  /// each provider is a name-centred badge sitting on a short vertical state
  /// line, at the point where its own inbound fan has settled and the links to
  /// the models begin. That is what makes the chain read as four stages without
  /// spending a fourth column on it.
  Widget _chainSegment(
    BuildContext context,
    ThemeData theme,
    bool animate, {
    required List<_FlowNode> left,
    required List<_Band> leftBands,
    required ({
      List<_FlowNode> providers,
      List<_FlowNode> models,
      List<_FlowLink> links,
    })
    chain,
    required List<_Band> providerBands,
    required List<_Band> modelBands,
    required double height,
    required double hubRadius,
    required double trunk,
  }) {
    return LayoutBuilder(
      builder: (context, inner) {
        final width = inner.maxWidth.isFinite ? inner.maxWidth : 420.0;
        // Three equal runs: IPs→hub, hub→providers, providers→models.
        final hubX = width / 3;
        final providerX = width * 2 / 3;
        final hubY = height / 2;
        // The provider column is the band set the hub's fan lands on. It is
        // shared by the link hop, the state line and the labels — a different
        // set for the labels than for the ribbons is what put the stage off
        // earlier.
        final providerColumn = providerBands;
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: _animated(
                animate,
                left,
                chain.models,
                extra: [
                  '${hubX.round()}/$providerX',
                  for (final l in chain.links) '${l.from}>${l.to}:${l.tokens}',
                ].join(','),
                (progress) => Stack(
                  children: [
                    // Hops 1 and 2, on the same painter as the flat views.
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _FlowPainter(
                          left: leftBands,
                          right: providerBands,
                          hubRadius: hubRadius,
                          leftStrandColor: theme.colorScheme.onSurface,
                          rightStrandColor: context.accent,
                          stateColor: context.accent,
                          guideColor: theme.colorScheme.onSurface.withValues(
                            alpha: 0.14,
                          ),
                          phases: 3,
                          rampContinues: true,
                          hubFraction: 1 / 3,
                          outboundEndFraction: 2 / 3,
                          // The hub's bar is sized from the same columns the
                          // flat views use — the IPs and the models — so the
                          // TresorOne mark sits at the same height whichever
                          // view is showing. Sizing it from the provider column
                          // instead makes it jump, because that column is
                          // deliberately shorter than the models it feeds.
                          trunk: trunk,
                          progress: progress,
                        ),
                      ),
                    ),
                    // Hop 3, from the provider column to the models.
                    Positioned.fill(
                      child: CustomPaint(
                        painter: _LinkPainter(
                          providers: providerColumn,
                          models: modelBands,
                          links: _linkBundles(chain),
                          color: context.accent,
                          progress: progress,
                          originFraction: 2 / 3,
                        ),
                      ),
                    ),
                    // A state line per provider, exactly like the hub's bar.
                    Positioned.fill(
                      child: IgnorePointer(
                        child: CustomPaint(
                          painter: _ProviderStateLine(
                            bands: providerColumn,
                            x: providerX,
                            width: _FlowPainter._stateWidth,
                            color: context.accent,
                            progress: progress,
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            // The hub mark, on its own bar.
            Positioned(
              left: hubX - hubRadius,
              top: hubY - hubRadius,
              width: hubRadius * 2,
              height: hubRadius * 2,
              child: _Hub(
                radius: hubRadius,
                tooltip: _hubTooltip(context, context.l10n),
              ),
            ),
            // The provider captions, over the flow. Deliberately NOT wrapped in
            // an IgnorePointer: each caption carries the provider's tooltip, so
            // it has to receive hover like every other column does.
            Positioned.fill(
              child: _overlayLabels(
                chain.providers,
                providerColumn,
                height,
                centerX: providerX,
                // Shed the count only when the app itself has gone into its
                // mobile layout, so the graph and the window chrome flip at the
                // same width. Keying this off the graph's own segment width hid
                // it long before the header went away, on windows that still had
                // plenty of room.
                showCount:
                    MediaQuery.sizeOf(context).width >=
                    Constants.mobileBreakpoint,
              ),
            ),
            // The total, hung directly under the hub's own state bar. It is
            // centred on [hubX], not on the segment: the bar is the node the
            // traffic lands on, so the figure has to sit on the bar's axis.
            Positioned(
              left: hubX - _totalCaptionWidth / 2,
              width: _totalCaptionWidth,
              top: math.min(hubY + trunk / 2 + 6, height - _totalCaptionHeight),
              child: IgnorePointer(
                child: SizedBox(
                  height: _totalCaptionHeight,
                  child: Text(
                    formatCompactTokenCount(stats.total.totalTokens),
                    textAlign: TextAlign.center,
                    // Same treatment as every other token figure in the graph.
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
                      letterSpacing: 0,
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  /// The provider captions, one per band: the token count just left of the
  /// stage's bar and the vendor icon just right of it.
  ///
  /// Splitting the caption across the bar keeps the bar itself the clean
  /// vertical edge the eye follows, and lets each half keep a normal label's
  /// type treatment instead of being squeezed into one column.
  Widget _overlayLabels(
    List<_FlowNode> nodes,
    List<_Band> bands,
    double height, {
    required double centerX,
    required bool showCount,
  }) {
    // A provider caption is one line, and it sits on its band's centre. No
    // floor clamp: pushing neighbours apart to guarantee the text never touches
    // moved each count off the ribbon it belongs to, while the icons beside them
    // stayed put — so the stage read as counts floating free of the flow. The
    // bands are now spaced from their own thicknesses rather than from a caption
    // height, so they can pack tightly; a count that overlaps its neighbour is
    // still readable because the rows are ranked, and the tooltip carries the
    // figure in full.
    const box = _compactLabelHeight;
    final limit = math.max(0.0, height - box);
    final tops = <double>[
      for (final band in bands)
        math.max(0.0, math.min(band.center - box / 2, limit)),
    ];
    // The count ends just short of the bar; the icon starts just past it.
    const countWidth = 68.0;
    const iconWidth = 26.0;
    const gap = 6.0;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < nodes.length; i++) ...[
          if (showCount)
            Positioned(
              left: centerX - gap - countWidth,
              width: countWidth,
              height: box,
              top: tops[i],
              child: _ProviderCount(node: nodes[i]),
            ),
          Positioned(
            left: centerX + gap,
            width: iconWidth,
            height: box,
            top: tops[i],
            child: _ProviderIcon(node: nodes[i]),
          ),
        ],
      ],
    );
  }

  /// Turns the chain's label-keyed links into the band indices the painter
  /// needs. Both stages are ranked the same way, so every link resolves.
  List<_LinkBundle> _linkBundles(
    ({List<_FlowNode> providers, List<_FlowNode> models, List<_FlowLink> links})
    chain,
  ) {
    final providerIndex = {
      for (var i = 0; i < chain.providers.length; i++)
        chain.providers[i].label: i,
    };
    final modelIndex = {
      for (var i = 0; i < chain.models.length; i++) chain.models[i].label: i,
    };
    return [
      for (final link in chain.links)
        if (providerIndex[link.from] != null && modelIndex[link.to] != null)
          _LinkBundle(
            from: providerIndex[link.from]!,
            to: modelIndex[link.to]!,
            tokens: link.tokens,
          ),
    ];
  }

  /// How many nodes to keep on a stage, reserving one slot for "Other".
  int _keptCount(int total) =>
      total <= maxNodes ? total : math.max(1, maxNodes - 1);

  /// The provider → model fan for [FlowRightSide.all].
  ///
  /// Both sides aggregate the same per-`(downstream_id, model)` rows, so reducing
  /// `stats.models` by `downstream_id` gives a link matrix that balances exactly:
  /// every provider's total equals the sum of the models it serves. Provider
  /// names are resolved from `stats.providers`, and any downstream that only
  /// appears in the model rows gets a fallback label rather than being dropped.
  ({List<_FlowNode> providers, List<_FlowNode> models, List<_FlowLink> links})
  _providerModelChain([AppLocalizations? localizations]) {
    final l10n = localizations ?? _englishLocalizations;
    final otherLabel = l10n.statsFlowOther;
    final providerNames = {
      for (final p in stats.providers) p.downstreamId: p.name,
    };
    final providerIcons = {
      for (final p in stats.providers)
        if (p.icon != null && p.icon!.isNotEmpty) p.downstreamId: p.icon!,
    };

    // Roll the per-(provider, model) rows up into provider totals, keeping the
    // models each one serves so the links can be drawn.
    final byProvider = <String, _ChainProvider>{};
    for (final row in stats.models) {
      final entry = byProvider.putIfAbsent(
        row.downstreamId,
        () => _ChainProvider(
          id: row.downstreamId,
          label: providerNames[row.downstreamId] ?? row.downstreamId,
          // A provider installed from a recipe names its icon slug exactly; one
          // made by hand is inferred from its name.
          iconId:
              providerIcons[row.downstreamId] ??
              providerNames[row.downstreamId] ??
              row.downstreamId,
          iconDeclared: providerIcons.containsKey(row.downstreamId),
        ),
      );
      entry.tokens += row.totalTokens;
      entry.requests += row.requestCount;
      entry.models.add(
        _ChainModel(
          label: row.model,
          iconId: row.model,
          tokens: row.totalTokens,
          requests: row.requestCount,
        ),
      );
    }

    // Rank by traffic, then fold the tail into "Other" on both stages so the
    // chain stays readable at the same [maxNodes] budget as the flat views.
    final rankedProviders = byProvider.values.toList()
      ..sort((a, b) => b.tokens.compareTo(a.tokens));

    final modelTotals = <String, _ChainModel>{};
    for (final provider in rankedProviders) {
      for (final model in provider.models) {
        final existing = modelTotals[model.label];
        if (existing == null) {
          modelTotals[model.label] = _ChainModel(
            label: model.label,
            iconId: model.iconId,
            tokens: model.tokens,
            requests: model.requests,
          );
        } else {
          existing.tokens += model.tokens;
          existing.requests += model.requests;
        }
      }
    }
    final rankedModels = modelTotals.values.toList()
      ..sort((a, b) => b.tokens.compareTo(a.tokens));

    // Keep the loudest of each, mapping the rest onto an "Other" bucket that
    // preserves token weight in the links.
    final keptProviders = <String>{
      for (final p in rankedProviders.take(_keptCount(rankedProviders.length)))
        p.id,
    };
    final keptModels = <String>{
      for (final m in rankedModels.take(_keptCount(rankedModels.length)))
        m.label,
    };
    String providerLabel(String id) =>
        keptProviders.contains(id) ? (providerNames[id] ?? id) : otherLabel;
    String modelLabel(String label) =>
        keptModels.contains(label) ? label : otherLabel;

    final providerTotals = <String, _ChainProvider>{};
    final modelTotalsOut = <String, _ChainModel>{};
    for (final provider in rankedProviders) {
      final pLabel = providerLabel(provider.id);
      final slot = providerTotals.putIfAbsent(
        pLabel,
        () => _ChainProvider(
          id: pLabel,
          label: pLabel,
          // Only a real provider keeps its icon; the "Other" bucket has no
          // single vendor, so it renders the generic glyph instead of
          // borrowing the icon of whichever provider created the slot.
          iconId: keptProviders.contains(provider.id) ? provider.iconId : null,
          iconDeclared:
              keptProviders.contains(provider.id) && provider.iconDeclared,
          muted: !keptProviders.contains(provider.id),
        ),
      );
      slot.tokens += provider.tokens;
      slot.requests += provider.requests;
      for (final model in provider.models) {
        final mLabel = modelLabel(model.label);
        final mSlot = modelTotalsOut.putIfAbsent(
          mLabel,
          () => _ChainModel(
            label: mLabel,
            // Same rule as providers: "Other" gets no vendor icon.
            iconId: keptModels.contains(model.label) ? model.iconId : null,
            muted: !keptModels.contains(model.label),
          ),
        );
        mSlot.tokens += model.tokens;
        mSlot.requests += model.requests;
      }
    }

    final links = <_FlowLink>[];
    final seen = <String>{};
    for (final provider in rankedProviders) {
      final pLabel = providerLabel(provider.id);
      for (final model in provider.models) {
        final mLabel = modelLabel(model.label);
        // Fold duplicate provider→model pairs (two "Other" rows) together.
        if (!seen.add('$pLabel\u0000$mLabel')) {
          final existing = links.firstWhere(
            (l) => l.from == pLabel && l.to == mLabel,
          );
          existing.tokens += model.tokens;
          continue;
        }
        links.add(_FlowLink(from: pLabel, to: mLabel, tokens: model.tokens));
      }
    }

    List<_FlowNode> toNodes(Iterable<_ChainProvider> items) => [
      for (final p in items)
        _FlowNode(
          label: p.label,
          iconId: p.iconId,
          iconDeclared: p.iconDeclared,
          tokens: p.tokens,
          requests: p.requests,
          muted: p.muted,
        ),
    ];
    List<_FlowNode> toModelNodes(Iterable<_ChainModel> items) => [
      for (final m in items)
        _FlowNode(
          label: m.label,
          iconId: m.iconId,
          tokens: m.tokens,
          requests: m.requests,
          muted: m.muted,
        ),
    ];

    // Keep "Other" last on both stages so the muted bucket never sits above a
    // real provider or model.
    final orderedProviders = providerTotals.values.toList()
      ..sort((a, b) {
        if (a.muted) return 1;
        if (b.muted) return -1;
        return b.tokens.compareTo(a.tokens);
      });
    final orderedModels = modelTotalsOut.values.toList()
      ..sort((a, b) {
        if (a.muted) return 1;
        if (b.muted) return -1;
        return b.tokens.compareTo(a.tokens);
      });
    return (
      providers: toNodes(orderedProviders),
      models: toModelNodes(orderedModels),
      links: links,
    );
  }

  /// Sort by traffic, keep the loudest [maxNodes] nodes, fold the tail into a
  /// single muted "Other" bundle so the graph stays readable.
  List<_FlowNode> _aggregate(AppLocalizations l10n, List<_FlowNode> nodes) {
    final sorted = nodes.toList()..sort((a, b) => b.tokens.compareTo(a.tokens));
    if (sorted.length <= maxNodes) return sorted;
    final kept = sorted.take(math.max(1, maxNodes - 1)).toList();
    final rest = sorted.skip(kept.length);
    kept.add(
      _FlowNode(
        label: l10n.statsFlowOther,
        tokens: rest.fold(0, (sum, n) => sum + n.tokens),
        requests: rest.fold(0, (sum, n) => sum + n.requests),
        muted: true,
      ),
    );
    return kept;
  }

  /// Stacked labels anchored to their bundle's vertical band.
  ///
  /// [bands] and [height] are shared with the painter, so a label always sits
  /// against the ribbon it names at every graph size.
  Widget _labels(
    BuildContext context,
    List<_FlowNode> nodes,
    List<_Band> bands,
    double height,
    bool alignRight, {

    /// Overlay labels sit *on* the flow instead of in a column beside it. They
    /// are centred on their band and paint above the ribbons, which is how the
    /// provider names read as nodes inside the chart.
    bool overlay = false,

    /// Put the token count before the name. Only the Clients column does this:
    /// its "Other" bucket reads as "2.0M Other", a quantity of unlabelled
    /// traffic, where on the right of the graph "Other 2.0M" reads as a name
    /// followed by its size. Same rule, different grammar on each side.
    bool countFirst = false,
  }) {
    // A caption is [_labelHeight] tall, so two of them collide whenever their
    // centres land closer than that. Proportional bands do exactly that: a
    // long tail of small nodes packs its centres tightly, because that is what
    // their traffic shares are.
    //
    // Pushing those captions apart — the old floor clamp — is what broke the
    // reading: it moved every name off the ribbon it belongs to and, once the
    // stack overran the canvas, made the column stop responding to height at
    // all. Instead, let a caption that has no room next to it collapse to a
    // single line. Its centre still sits on its band, so the name stays with
    // its flow, and the block simply gets shorter rather than moving sideways.
    // The box stays one caption tall whatever the content: it is only the
    // *centring* height, and the block inside is free to be shorter. Sizing the
    // box itself to the compact content would move the caption off its band.
    final limit = math.max(0.0, height - _labelHeight);
    final tops = <double>[
      for (final band in bands)
        math.max(0.0, math.min(band.center - _labelHeight / 2, limit)),
    ];
    if (overlay) {
      // Overlay labels are centred horizontally on the seam and vertically on
      // their band, so the name belongs to the flow passing behind it.
      return Stack(
        clipBehavior: Clip.none,
        children: [
          for (var i = 0; i < nodes.length; i++)
            Positioned(
              left: 0,
              right: 0,
              height: _labelHeight,
              top: tops[i],
              child: Center(
                child: _FlowLabel(
                  node: nodes[i],
                  alignRight: alignRight,
                  onFlow: true,
                  countFirst: countFirst,
                ),
              ),
            ),
        ],
      );
    }
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < nodes.length; i++)
          Positioned(
            left: 0,
            right: 0,
            height: _labelHeight,
            top: tops[i],
            child: _FlowLabel(
              node: nodes[i],
              alignRight: alignRight,
              countFirst: countFirst,
            ),
          ),
      ],
    );
  }

  /// Entry animation: bundles grow out from their node once, then stay put.
  ///
  /// Replays when the traffic behind the graph actually changes — a new range,
  /// or a different right-hand dimension — so switching either re-reads the flow
  /// from the top instead of silently swapping the ribbons. A background refresh
  /// that returns the same numbers must *not* replay it: the Dashboard polls
  /// stats once a minute, and replaying on every fetch made the graph animate on
  /// its own roughly that often.
  Widget _animated(
    bool animate,
    List<_FlowNode> left,
    List<_FlowNode> right,
    Widget Function(double progress) builder, {

    /// Extra state the animation depends on, for segments that draw more than
    /// their two columns — the provider → model hop is weighted by the links, so
    /// a change there has to replay it even when the columns are unchanged.
    String extra = '',
  }) {
    if (!animate) return builder(1);
    return _FlowEntryAnimation(
      signature: _signature(left, right, extra: extra),
      builder: builder,
    );
  }

  /// Identifies what the graph is currently drawing.
  ///
  /// [UsageStats] has no value equality, so a plain `identical` check treated
  /// every poll response as new data. Comparing the rendered nodes instead means
  /// a refresh only replays the animation when something on screen really moved.
  String _signature(
    List<_FlowNode> left,
    List<_FlowNode> right, {
    String extra = '',
  }) => [
    rightSide.name,
    for (final n in left) '${n.label}:${n.tokens}',
    '|',
    for (final n in right) '${n.label}:${n.tokens}',
    if (extra.isNotEmpty) '|$extra',
  ].join(',');
}

/// Drives the graph's entry animation, restarting it when its inputs change.
///
/// A `TweenAnimationBuilder` with a fixed `0 → 1` tween only animates on its
/// first build, so refreshing the range or swapping the right-hand dimension
/// would repaint the ribbons with no motion at all. Owning an
/// [AnimationController] lets the same widget replay on demand.
class _FlowEntryAnimation extends StatefulWidget {
  /// Changes only when what the graph draws changes — see
  /// [TokenFlowGraph._signature].
  final String signature;
  final Widget Function(double progress) builder;

  const _FlowEntryAnimation({required this.signature, required this.builder});

  @override
  State<_FlowEntryAnimation> createState() => _FlowEntryAnimationState();
}

class _FlowEntryAnimationState extends State<_FlowEntryAnimation>
    with SingleTickerProviderStateMixin {
  /// Linear on purpose. The painter splits this value into two sequential
  /// phases, each eased inside the painter where its own 0..1 range is known;
  /// easing the whole tween here would distort that split.
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..forward();

  @override
  void didUpdateWidget(covariant _FlowEntryAnimation oldWidget) {
    super.didUpdateWidget(oldWidget);
    // Replay only when what the graph draws actually differs. Keying off the
    // UsageStats instance instead would restart on every background poll, which
    // is why the graph seemed to animate by itself about once a minute.
    if (widget.signature != oldWidget.signature) {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _controller,
    builder: (context, _) => widget.builder(_controller.value),
  );
}

/// One provider → model link in the [FlowRightSide.all] chain.
///
/// Carries the tokens that particular pair handled, so the ribbons between the
/// two stages are weighted by real traffic rather than split evenly.
class _FlowLink {
  final String from;
  final String to;
  int tokens;

  _FlowLink({required this.from, required this.to, required this.tokens});
}

/// Accumulator for one provider while the chain is being assembled.
class _ChainProvider {
  final String id;
  final String label;
  final String? iconId;
  final bool iconDeclared;
  final bool muted;
  int tokens = 0;
  int requests = 0;
  final List<_ChainModel> models = [];

  _ChainProvider({
    required this.id,
    required this.label,
    this.iconId,
    this.iconDeclared = false,
    this.muted = false,
  });
}

/// Accumulator for one model while the chain is being assembled.
class _ChainModel {
  final String label;
  final String? iconId;
  final bool muted;
  int tokens;
  int requests;

  _ChainModel({
    required this.label,
    this.iconId,
    this.tokens = 0,
    this.requests = 0,
    this.muted = false,
  });
}

/// One node on either side of the graph.
class _FlowNode {
  final String label;

  /// Model / provider id used to resolve the leading [ModelIcon]. `null` for
  /// client IPs (they get a generic device glyph) and for "Other".
  final String? iconId;

  /// [iconId] is a slug a provider recipe declared, so it is resolved verbatim.
  final bool iconDeclared;
  final int tokens;
  final int requests;
  final bool muted;

  const _FlowNode({
    required this.label,
    this.iconId,
    this.iconDeclared = false,
    required this.tokens,
    required this.requests,
    this.muted = false,
  });
}

/// English strings for the debug helpers, which have no [BuildContext].
final AppLocalizations _englishLocalizations = lookupAppLocalizations(
  const Locale('en'),
);

/// The vertical slice a node's ribbon bundle occupies, in graph coordinates.
class _Band {
  /// Vertical centre of the bundle — also where the node's label is anchored.
  final double center;

  /// Height of the bundle where it leaves the label column.
  final double thickness;

  const _Band(this.center, this.thickness);
}

/// Height one label needs, and therefore the smallest comfortable gap between
/// two bundles' centres.
const double _labelHeight = 44.0;

/// Air between a label column and the ribbons it names.
const double _labelGap = 8.0;

/// One line of label text, which is all a compact caption occupies.
const double _compactLabelHeight = 18.0;

/// Height of the row of stage names under the flow.
const double _captionHeight = 16.0;

/// The text a node shows on hover, shared by every part of its caption.
String _nodeTooltip(_FlowNode node, AppLocalizations l10n) =>
    '${node.label}\n'
    '${l10n.statsFlowTotals(formatCompactTokenCount(node.tokens), '${node.requests}')}';

/// The token count for a provider band, sat just left of its bar.
///
/// Styled exactly like the client-IP column's count: one style for every token
/// figure in the graph, so the provider stage does not read as a different kind
/// of number than the stages around it.
class _ProviderCount extends StatelessWidget {
  final _FlowNode node;

  const _ProviderCount({required this.node});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Tooltip(
      message: _nodeTooltip(node, context.l10n),
      child: Align(
        alignment: Alignment.centerRight,
        child: Text(
          formatCompactTokenCount(node.tokens),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.right,
          style: theme.textTheme.labelSmall?.copyWith(
            color: theme.colorScheme.onSurface.withValues(alpha: 0.5),
            letterSpacing: 0,
            // Lifts the figure off the ribbon it sits on.
            shadows: [Shadow(color: theme.colorScheme.surface, blurRadius: 2)],
          ),
        ),
      ),
    );
  }
}

/// The vendor icon for a provider band, sat just right of its bar.
class _ProviderIcon extends StatelessWidget {
  final _FlowNode node;

  const _ProviderIcon({required this.node});

  @override
  Widget build(BuildContext context) {
    if (node.iconId == null) return const SizedBox.shrink();
    // The same widget the model column uses, at the same size, so a provider and
    // a model are the same kind of mark on the graph.
    final icon = ModelIcon(
      modelId: node.iconId!,
      declaredSlug: node.iconDeclared,
      size: 18,
    );
    return Tooltip(
      message: _nodeTooltip(node, context.l10n),
      child: Center(child: icon),
    );
  }
}

/// How tall the provider column is relative to the model column.
///
/// The provider stage is a waypoint, not a destination: drawing it slightly
/// shorter than the column it feeds makes the traffic read as gathering there
/// before it fans out into the models.
const double _providerColumnScale = 0.8;

/// Height reserved for the total-tokens caption under the state bar.
const double _totalCaptionHeight = 16.0;

/// Width of the box the total-tokens caption is centred in, so it hangs on the
/// hub's axis rather than being stretched across the whole flow.
const double _totalCaptionWidth = 96.0;

/// Vertical clearance kept between neighbouring bundles.
///
/// Even when two nodes have identical token shares their hairline fans must not
/// touch: without this they meet at a shared edge and the strands read as one
/// scrambled knot instead of two distinct flows.
const double _bandGap = 4.0;

/// Places one side's bundles down the graph.
///
/// Each node's bundle is centred on the middle of the slice its token share
/// would give it, so ribbon thickness reads as traffic. Centres are then
/// relaxed top-down so that neighbours always clear each other — the gap
/// between two of them has to satisfy *both* the caption (always
/// [_labelHeight] tall) and the two bundles themselves, plus [_bandGap] of air.
/// Resolving both constraints together is what keeps a dominant node's thick
/// fan from running into the next one.
List<_Band> _layoutBands(List<int> tokens, double height) {
  if (tokens.isEmpty) return const [];
  final count = tokens.length;
  final total = tokens.fold<int>(0, (sum, t) => sum + t);

  double shareOf(int i) => total <= 0 ? 1 / count : tokens[i] / total;

  // Place the ribbons top to bottom and let the gaps take up the slack.
  //
  // A band's thickness is capped, so the column cannot simply be partitioned by
  // share: a node holding 72% of the traffic gets 44pt, not 72% of the height,
  // and the height it did not use has to go somewhere. Parking each node at its
  // share midpoint leaves that unused height as a hole beneath it — which is
  // what put a 68pt gap between the first two rows and started the flow a third
  // of the way down.
  //
  // Spreading the slack across the gaps instead keeps the column's first ribbon
  // at the top and its last at the bottom. Proportion is still the reading, but
  // it is carried by thickness — which is exact — rather than by the y of a
  // node's centre, which the cap makes meaningless.
  final outer = _labelHeight / 2;
  final usable = math.max(0.0, height - outer * 2);
  final natural = [
    for (var i = 0; i < count; i++) _thicknessFor(shareOf(i), height),
  ];
  final used = natural.fold<double>(0, (sum, t) => sum + t);
  // When the bundles plus the minimum gaps do not fit, every bundle gives up the
  // same fraction of its height rather than the layout falling back to equal
  // slabs. The gaps keep their floor, so the rows stay separated and the column
  // stays a scale model of the shares.
  final fitGaps = count > 1 ? _bandGap * (count - 1) : 0.0;
  final scale = used + fitGaps > usable && used > 0
      ? math.max(0.0, (usable - fitGaps) / used)
      : 1.0;
  final thickness = [for (final t in natural) math.max(2.0, t * scale)];
  final gap = count > 1
      ? math.max(
          _bandGap,
          (usable - thickness.fold<double>(0, (sum, t) => sum + t)) /
              (count - 1),
        )
      : 0.0;
  final out = <_Band>[];
  var cursor = outer;
  for (var i = 0; i < count; i++) {
    out.add(_Band(cursor + thickness[i] / 2, thickness[i]));
    cursor += thickness[i] + gap;
  }
  return out;
}

/// How tall a bundle is for a node holding [share] of its side's traffic.
///
/// Thin bundles only stack into a readable band up to a point; past that the
/// extra height would just smear the hairlines together.
double _thicknessFor(double share, double height) =>
    math.min(_labelHeight, math.max(8.0, share * height * 0.7));

/// The vertical extents [TokenFlowGraph] gives each of one side's bundles.
///
/// Exposed so the anti-overlap guarantee can be asserted directly: no two
/// bundles may share pixels, whatever the traffic distribution. Each entry is
/// `(top, bottom)` in graph coordinates.
/// The provider → model chain [TokenFlowGraph] renders in [FlowRightSide.all].
///
/// Exposed so the link matrix can be asserted directly: every provider's
/// outgoing links must sum to that provider's own total, and every model's
/// incoming links to that model's total, or the two stages would not line up.
@visibleForTesting
({
  List<({String label, int tokens, String? iconId})> providers,
  List<({String label, int tokens, String? iconId})> models,
  List<({String from, String to, int tokens})> links,
})
debugProviderModelChain(UsageStats stats, {int maxNodes = 5}) {
  final graph = TokenFlowGraph(stats: stats, maxNodes: maxNodes);
  final chain = graph._providerModelChain();
  return (
    providers: [
      for (final p in chain.providers)
        (label: p.label, tokens: p.tokens, iconId: p.iconId),
    ],
    models: [
      for (final m in chain.models)
        (label: m.label, tokens: m.tokens, iconId: m.iconId),
    ],
    links: [
      for (final l in chain.links) (from: l.from, to: l.to, tokens: l.tokens),
    ],
  );
}

/// The painter that draws the provider → model hop of [FlowRightSide.all].
///
/// Exposed so its ribbons can be counted directly: the hop must paint one
/// ribbon per link rather than one per model, which is what makes it a real
/// weighted stage instead of a flat fan.
@visibleForTesting
CustomPainter debugLinkPainter(UsageStats stats, {double progress = 1}) {
  final graph = TokenFlowGraph(stats: stats);
  final chain = graph._providerModelChain();
  const height = 260.0;
  final providerBands = _layoutBands([
    for (final p in chain.providers) p.tokens,
  ], height);
  final modelBands = _layoutBands([
    for (final m in chain.models) m.tokens,
  ], height);
  return _LinkPainter(
    providers: providerBands,
    models: modelBands,
    links: graph._linkBundles(chain),
    color: const Color(0xFF00A0A0),
    progress: progress,
  );
}

/// The bars drawn at the provider stage, one per provider.
///
/// Exposed so a test can assert that each bar is exactly as tall as the ribbon
/// it marks — any overhang makes the bar poke out past the flow it sits level
/// with.
@visibleForTesting
CustomPainter debugProviderStateLine(UsageStats stats, {double progress = 1}) {
  final graph = TokenFlowGraph(stats: stats);
  final chain = graph._providerModelChain();
  const height = 260.0;
  return _ProviderStateLine(
    bands: _layoutBands([for (final p in chain.providers) p.tokens], height),
    x: 100,
    width: 3,
    color: const Color(0xFF00A0A0),
    progress: progress,
  );
}

/// The bands [TokenFlowGraph] actually lays a column out on, given its own
/// height budget. Exposed so tests can assert the geometry the widget uses
/// rather than re-deriving it.
/// The trunk height [TokenFlowGraph] uses for a given graph height.
///
/// Exposed so a test can assert that every column fills the same band the hops
/// travel through — the property that keeps the chain from tapering.
@visibleForTesting
double debugTrunkHeight(double canvasHeight) =>
    _FlowPainter.trunkHeight(const [], const [], canvasHeight);

/// The bands a painter was constructed with, plus the trunk height it uses.
///
/// Exposed so a test can assert on the geometry the widget actually paints with,
/// instead of re-deriving it from the layout and testing only the derivation.
@visibleForTesting
({
  List<({double top, double bottom})> left,
  List<({double top, double bottom})> right,
  double trunk,
})
debugPainterBands(CustomPainter painter) {
  List<({double top, double bottom})> extents(List<_Band> bands) => [
    for (final b in bands)
      (top: b.center - b.thickness / 2, bottom: b.center + b.thickness / 2),
  ];
  if (painter is _FlowPainter) {
    return (
      left: extents(painter.left),
      right: extents(painter.right),
      trunk: painter._paintedTrunk ?? 0,
    );
  }
  if (painter is _LinkPainter) {
    return (
      left: extents(painter.providers),
      right: extents(painter.models),
      trunk: 0,
    );
  }
  throw ArgumentError('not a flow painter: ${painter.runtimeType}');
}

@visibleForTesting
List<({double top, double bottom})> debugFittedExtents(
  List<int> tokens, {
  double height = 260.0,
}) {
  final trunk = debugTrunkHeight(height);
  return [
    for (final band in _FlowPainter.debugTrunk(
      _layoutBands(tokens, height),
      height / 2,
      trunk,
    ))
      (
        top: band.center - band.thickness / 2,
        bottom: band.center + band.thickness / 2,
      ),
  ];
}

@visibleForTesting
List<({double top, double bottom})> debugBandExtents(
  List<int> tokens,
  double height,
) => [
  for (final band in _layoutBands(tokens, height))
    (
      top: band.center - band.thickness / 2,
      bottom: band.center + band.thickness / 2,
    ),
];

class _FlowLabel extends StatelessWidget {
  final _FlowNode node;
  final bool alignRight;

  /// When true the label sits on top of a ribbon instead of in a column beside
  /// it. It is still a plain label — icon, name, count — but the type gets a
  /// hairline halo so it stays readable where it crosses the flow.
  final bool onFlow;

  /// Draw the token count before the name rather than after it. Set for the
  /// Clients column only.
  final bool countFirst;

  const _FlowLabel({
    required this.node,
    required this.alignRight,
    this.onFlow = false,
    this.countFirst = false,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.5);

    final icon = node.iconId != null
        ? ModelIcon(
            modelId: node.iconId!,
            declaredSlug: node.iconDeclared,
            size: 18,
          )
        : node.muted
        ? null
        : Icon(
            Icons.laptop_mac_outlined,
            size: 16,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
          );

    final tooltip = _nodeTooltip(node, context.l10n);

    // On the flow the label is the same icon-name-count block the model column
    // uses. Only the type treatment differs: a soft halo in the surface colour
    // lifts it off a ribbon without the pill the first pass wrapped it in.
    final halo = onFlow
        ? [Shadow(color: theme.colorScheme.surface, blurRadius: 2)]
        : null;

    // "Other" is a bucket for everything the graph folded away, not a node with
    // a ribbon of its own worth naming under. Stacking its count beneath the
    // name made it read like one of the models above it; putting the count
    // beside the name marks it as an aside and keeps the block one line tall,
    // which matters because it is usually the row with the least room.
    final inline = node.muted;

    final row = Row(
      mainAxisAlignment: alignRight
          ? MainAxisAlignment.end
          : MainAxisAlignment.start,
      mainAxisSize: onFlow ? MainAxisSize.min : MainAxisSize.max,
      children: [
        if (!alignRight && icon != null) ...[icon, const SizedBox(width: 8)],
        if (inline && countFirst)
          Padding(
            padding: const EdgeInsets.only(right: 6),
            child: Text(
              formatCompactTokenCount(node.tokens),
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: muted,
                letterSpacing: 0,
                shadows: halo,
              ),
            ),
          ),
        Flexible(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: alignRight
                ? CrossAxisAlignment.end
                : CrossAxisAlignment.start,
            children: [
              Text(
                node.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: node.muted ? muted : null,
                  shadows: halo,
                ),
              ),
              if (!inline)
                Text(
                  formatCompactTokenCount(node.tokens),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  // One style for every token count in the graph — the IP
                  // column's. A compact caption loses its name, so it is
                  // tempting to promote the count to fill the space, but that
                  // makes one stage read as a different kind of number than the
                  // stages around it.
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: muted,
                    letterSpacing: 0,
                    shadows: halo,
                  ),
                ),
            ],
          ),
        ),
        if (inline && !countFirst)
          Padding(
            padding: EdgeInsets.only(left: alignRight ? 0 : 6, right: 6),
            child: Text(
              formatCompactTokenCount(node.tokens),
              maxLines: 1,
              style: theme.textTheme.labelSmall?.copyWith(
                color: muted,
                letterSpacing: 0,
                shadows: halo,
              ),
            ),
          ),
        if (alignRight && icon != null) ...[const SizedBox(width: 8), icon],
      ],
    );

    return Tooltip(message: tooltip, child: row);
  }
}

/// The hub: the TresorOne mark in a ring, with the total traffic on hover.
class _Hub extends StatelessWidget {
  final double radius;
  final String tooltip;

  const _Hub({required this.radius, required this.tooltip});

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: tooltip,
      child: Container(
        padding: EdgeInsets.all(radius * 0.1),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          // Deliberately unpainted, and with no shadow. The art is already a
          // round mark on a transparent field, so filling the disc would show
          // through its transparent corners as a pale patch inside the ring,
          // and a box shadow would do the same through the unpainted interior.
          // The ring alone separates the hub from the flow behind it.
          border: Border.all(
            color: context.accent.withValues(alpha: 0.5),
            width: 1.5,
          ),
        ),
        // The art is round, but clipping matches the ring's silhouette exactly
        // and keeps a future square mark from poking through.
        child: ClipOval(
          child: Image.asset(
            'assets/images/logo_TresorOne_without_border.png',
            fit: BoxFit.contain,
            errorBuilder: (context, _, _) =>
                Icon(Icons.hub_outlined, size: radius, color: context.accent),
          ),
        ),
      ),
    );
  }
}

/// Entry-animation timing for [TokenFlowGraph], split into its two phases.
///
/// The graph reads as one left-to-right stream: the inbound flows grow from the
/// client IPs into the hub, and only once they arrive do the outbound flows
/// leave the hub for the downstreams. Exposed (rather than private to the
/// painter) so the ordering is directly testable.
class TokenFlowAnimation {
  const TokenFlowAnimation._();

  /// How much of the inbound (left) half is drawn at [progress] (0..1).
  ///
  /// Both halves are two units of *one* continuous amount of work, with the
  /// inbound consuming the first unit and the outbound the second. The work is
  /// accumulated from a single rate that only ever decreases — see [_work].
  ///
  /// Easing the halves as two separate curves made the flow visibly stutter:
  /// the inbound half braked to a stop at the hub, then the outbound half
  /// restarted at speed and braked again, giving fast → slow → fast → slow.
  /// Sharing one deceleration across the whole animation gives the single
  /// fast → slow run the motion should have.
  static double inboundReveal(double progress) => reveal(progress, 0, 2);

  /// How much of the outbound (right) half is drawn at [progress] (0..1).
  ///
  /// Stays at 0 until the inbound half has fully arrived.
  static double outboundReveal(double progress) => reveal(progress, 1, 2);

  /// How much of [phase] out of [phases] sequential hops is drawn at [progress].
  ///
  /// The graph is one left-to-right stream no matter how many hops it has: the
  /// two-stage views have an inbound and an outbound hop, while
  /// [FlowRightSide.all] has three (IPs → hub, hub → providers,
  /// providers → models), each starting only once the one before it landed.
  static double reveal(double progress, int phase, int phases) =>
      (_eased(progress) * phases - phase).clamp(0.0, 1.0);

  /// Fraction of the whole animation completed by [progress], 0..1.
  ///
  /// The rate starts at its peak and decays linearly to zero, so the flow is
  /// fastest on the first IP and settles as it reaches the last node.
  /// Integrating `rate(p) = 2 * (1 - p)` over 0..1 gives
  /// `1 - (1 - p)²`, which reaches exactly 1 at the end.
  ///
  /// Sharing this one deceleration across every hop is what keeps the motion a
  /// single fast → slow run instead of braking and restarting at each stage.
  static double _eased(double progress) {
    final p = progress.clamp(0.0, 1.0);
    return 1 - (1 - p) * (1 - p);
  }
}

class _FlowPainter extends CustomPainter {
  /// The nodes of the first stage, whose bundles fan into the hub.
  final List<_Band> left;

  /// The nodes of the second stage, which the hub fans out into.
  final List<_Band> right;

  final double hubRadius;

  /// Opaque base colours for each side. Their opacity is applied per-pixel by
  /// the strand gradients, not baked in here.
  final Color leftStrandColor;
  final Color rightStrandColor;
  final Color stateColor;
  final Color guideColor;

  /// Total sequential hops the graph draws. Two in the flat views, three in
  /// [FlowRightSide.all], where a further segment adds the model hop.
  final int phases;

  final double progress;

  /// True when a further stage continues the outbound ramp, in which case the
  /// hub fan only firms up halfway instead of all the way.
  final bool rampContinues;

  /// Where the hub sits across the width, as a fraction. The flat views centre
  /// it (0.5); the chain puts it a third of the way in so the provider column
  /// and the model column both fit after it.
  final double hubFraction;

  /// Where the hub's fan ends, as a fraction of the width. The chain stops it at
  /// the provider column so the links to the models can continue from there.
  final double outboundEndFraction;

  /// The band both sides pass through the hub. Every column is fitted to this
  /// same height, so the hops neither taper nor swell between stages.
  final double? trunk;

  /// The height the hub bar was drawn at on the last paint, whether [trunk] was
  /// passed in or derived from the canvas. Recorded during paint because only
  /// then is the canvas height known. Exposed for tests: the graph must show the
  /// same hub whichever view is selected.
  double? _paintedTrunk;

  _FlowPainter({
    required this.left,
    required this.right,
    required this.hubRadius,
    required this.leftStrandColor,
    required this.rightStrandColor,
    required this.stateColor,
    required this.guideColor,
    this.phases = 2,
    this.rampContinues = false,
    this.hubFraction = 0.5,
    this.outboundEndFraction = 1.0,
    this.trunk,
    required this.progress,
  });

  /// Width of the Sankey "state" bar standing where the two flows meet.
  static const _stateWidth = 3.0;

  /// Opacity ramp of the inbound (left) strands, left to right: firmest at the
  /// client IPs, faintest where they reach the hub.
  static const _inboundStartAlpha = 0.35;
  static const _inboundEndAlpha = 0.1;

  /// Opacity ramp of the outbound strands, left to right: it picks up at the hub
  /// where the inbound flow landed, then firms up towards the next column.
  static const _outboundStartAlpha = 0.1;
  static const _outboundEndAlpha = 0.35;

  /// Where the outbound ramp stops when a further stage continues it.
  ///
  /// The chain's model hop picks the ramp up from exactly this alpha, so the two
  /// segments read as one stream firming up towards the models rather than
  /// restarting half-faded at the provider column.
  static const _outboundMidAlpha = 0.225;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final hubX = size.width * hubFraction;
    final hubY = size.height / 2;
    final hubCenter = Offset(hubX, hubY);

    // Both sides must pass through the *same* band, or the conjunction reads as
    // two flows of different sizes meeting at a seam. One shared height is
    // resolved first, and both sides are scaled into it.
    final trunkHeight =
        trunk ?? _FlowPainter.trunkHeight(left, right, size.height);
    _paintedTrunk = trunkHeight;
    final leftTrunk = _trunk(left, hubY, trunkHeight);
    final rightTrunk = _trunk(right, hubY, trunkHeight);
    // Staged reveal, always left to right: nothing downstream moves until what
    // feeds it has arrived.
    final inboundReveal = TokenFlowAnimation.reveal(progress, 0, phases);
    final outboundReveal = TokenFlowAnimation.reveal(progress, 1, phases);

    // Everything here is masked out of the hub's disc. Cutting the strands at a
    // fixed x instead would leave a straight vertical edge behind the logo,
    // which reads as a rectangular hole punched through the flow. Clipping to
    // the circle lets the ribbons run right up to the ring and stop against its
    // silhouette, the way the reference chart's flows disappear behind its hub.
    canvas.saveLayer(Offset.zero & size, Paint());
    final hubHole = Path()
      ..addOval(
        Rect.fromCircle(center: hubCenter, radius: hubRadius + _hubClearance),
      );
    canvas.clipPath(
      Path.combine(
        PathOperation.difference,
        Path()..addRect(Offset.zero & size),
        hubHole,
      ),
    );

    // Hairline through the hub, as in the reference chart's axis. The state bar
    // paints over its middle, so it only shows above and below the conjunction.
    _paintGuide(canvas, size, hubX);

    for (var i = 0; i < left.length; i++) {
      _paintBundle(
        canvas,
        outer: left[i],
        inner: leftTrunk[i],
        outerX: 0,
        innerX: hubX,
        gradient: _strandGradient(
          outerX: 0,
          innerX: hubX,
          from: _inboundStartAlpha,
          to: _inboundEndAlpha,
          base: leftStrandColor,
        ),
        reveal: inboundReveal,
        // Inbound strands already start at the label column, so growth towards
        // the hub is the path's natural direction.
        fromInner: false,
      );
    }
    // The hub fan ends at the next stage's column: the far edge in the flat
    // views, the provider column in the chain.
    final outboundEndX = size.width * outboundEndFraction;
    for (var i = 0; i < right.length; i++) {
      _paintBundle(
        canvas,
        outer: right[i],
        inner: rightTrunk[i],
        outerX: outboundEndX,
        innerX: hubX,
        gradient: _strandGradient(
          outerX: hubX,
          innerX: outboundEndX,
          from: _outboundStartAlpha,
          to: rampContinues ? _outboundMidAlpha : _outboundEndAlpha,
          base: rightStrandColor,
        ),
        reveal: outboundReveal,
        // Outbound strands are built from the right edge inwards, so their
        // natural growth points *left*. Reversing makes them depart the hub and
        // travel rightwards, continuing the inbound stream instead of flowing
        // back towards the middle.
        fromInner: true,
      );
    }

    // The state bar is the node the inbound flow lands on, so it grows with it.
    _paintState(canvas, hubX, trunkHeight * inboundReveal, size.height);

    canvas.restore();
  }

  /// The Sankey "state": a bold vertical bar standing at the conjunction, as
  /// tall as the band both sides flow through.
  ///
  /// It is what makes the middle read as one node receiving and emitting traffic
  /// rather than two fans meeting in mid-air. Drawn inside the hub mask, it
  /// stops at the ring and resumes below it.
  void _paintState(Canvas canvas, double hubX, double height, double canvasH) {
    final top = (canvasH - height) / 2;
    final rect = RRect.fromRectAndRadius(
      Rect.fromLTWH(hubX - _stateWidth / 2, top, _stateWidth, height),
      const Radius.circular(_stateWidth / 2),
    );
    canvas.drawRRect(rect, Paint()..color = stateColor);
  }

  @visibleForTesting
  static double sumThickness(List<_Band> bands) =>
      bands.fold<double>(0, (total, band) => total + band.thickness);

  /// The visible top-to-bottom height of a column, gaps included.
  ///
  /// This is what the eye measures as the column's height, so anything that
  /// scales a column relative to another must use it rather than the sum of the
  /// band thicknesses.
  static double spanOf(List<_Band> bands) => bands.isEmpty
      ? 0.0
      : bands.last.center +
            bands.last.thickness / 2 -
            (bands.first.center - bands.first.thickness / 2);

  /// Height of the single band both sides pass through the hub.
  ///
  /// Both sides are scaled into *this* height, so the conjunction presents one
  /// clean edge instead of the taller side overhanging the shorter one — the two
  /// flows line up exactly at the state bar.
  ///
  /// The height is at least half the graph, which is what stops the middle from
  /// pinching to a nub behind the icon: the ribbons keep most of their vertical
  /// extent as they converge, and the state bar reads as a proper Sankey node.
  /// Height of the single band both sides pass through the hub.
  ///
  /// Both sides are scaled into *this* height, so the conjunction presents one
  /// clean edge instead of the taller side overhanging the shorter one — the two
  /// flows line up exactly at the state bar.
  ///
  /// The height is at least half the graph, which is what stops the middle from
  /// pinching to a nub behind the icon: the ribbons keep most of their vertical
  /// extent as they converge, and the state bar reads as a proper Sankey node.
  /// It is capped so the fan never runs off the top and bottom.
  ///
  /// Note this is *not* the full canvas: a trunk as tall as the canvas makes the
  /// hubs band as tall as every column combined, which flattens each column into
  /// an equal slab and throws away the proportional reading.
  static double trunkHeight(
    List<_Band> left,
    List<_Band> right,
    double canvasHeight,
  ) {
    final natural = math.max(sumThickness(left), sumThickness(right));
    return math.min(
      math.max(natural, canvasHeight * 0.5),
      math.max(canvasHeight - 24, 48.0),
    );
  }

  /// Stack one side's bundles into the shared band through the hub, preserving
  /// their order and relative thickness.
  ///
  /// A small gap is kept between neighbours so adjacent fans stay legible where
  /// they run closest together. The band's outer edges still land exactly on
  /// [height], which is what makes the two sides meet flush at the state bar.
  static List<_Band> _trunk(List<_Band> bands, double hubY, double height) {
    return debugTrunk(bands, hubY, height);
  }

  /// The same stacking, exposed so the chain's middle stage can line its own
  /// hop up with where the hub's fan actually landed.
  @visibleForTesting
  static List<_Band> debugTrunk(List<_Band> bands, double hubY, double height) {
    if (bands.isEmpty) return const [];
    final sum = sumThickness(bands);
    // Leave room for the gaps first, so the bundles still fill the band end to
    // end once they are spread out.
    final gap = bands.length > 1 ? math.min(_bandGap, height * 0.03) : 0.0;
    final usable = height - gap * (bands.length - 1);
    // Stretch and squeeze alike: both sides must fill the shared band exactly,
    // or their edges will not meet.
    final scale = sum > 0 ? usable / sum : 1.0;
    var y = hubY - height / 2;
    final out = <_Band>[];
    for (final band in bands) {
      final thickness = band.thickness * scale;
      out.add(_Band(y + thickness / 2, thickness));
      y += thickness + gap;
    }
    return out;
  }

  /// Gap between the strands' cut edge and the hub ring, so the ring itself
  /// stays legible against the ribbons.
  static const _hubClearance = 2.0;

  void _paintGuide(Canvas canvas, Size size, double hubX) {
    final paint = Paint()
      ..color = guideColor
      ..strokeWidth = 1;
    const dash = 3.0;
    const gap = 4.0;
    var y = 4.0;
    while (y < size.height - 4) {
      canvas.drawLine(
        Offset(hubX, y),
        Offset(hubX, math.min(y + dash, size.height - 4)),
        paint,
      );
      y += dash + gap;
    }
  }

  /// Horizontal alpha ramp for one side's strands, spanning exactly the segment
  /// the strands occupy.
  ///
  /// Both sides share the same opaque base colour and differ only in the ramp,
  /// so the two ramps meet at the same alpha on either side of the state bar
  /// — the flow looks continuous through the hub rather than stepping at it.
  Shader _strandGradient({
    required double outerX,
    required double innerX,
    required double from,
    required double to,
    required Color base,
  }) {
    return LinearGradient(
      colors: [
        base.withValues(alpha: from),
        base.withValues(alpha: to),
      ],
    ).createShader(
      Rect.fromLTRB(math.min(outerX, innerX), 0, math.max(outerX, innerX), 1),
    );
  }

  /// Draws one node's ribbon: a solid filled band sweeping from its slice of the
  /// label column into its slice of the hub trunk.
  ///
  /// The two edges are the same cubic curves the hairline fan used, taken at its
  /// extremes, so the outline is unchanged — only the interior is now filled
  /// instead of being suggested by a bundle of strokes.
  ///
  /// [reveal] drives the entry animation for this half only (0 = nothing drawn,
  /// 1 = complete). [fromInner] flips which end the ribbon grows from, so the
  /// right-hand side can travel away from the hub instead of towards it.
  void _paintBundle(
    Canvas canvas, {
    required _Band outer,
    required _Band inner,
    required double outerX,
    required double innerX,
    required Shader gradient,
    required double reveal,
    required bool fromInner,
  }) {
    if (reveal <= 0) return;
    final ribbon = _ribbonPath(outer, inner, outerX, innerX);

    // A filled region cannot be trimmed along a path the way strokes can, so the
    // reveal is a wipe instead: clip to the part of the sweep that has been
    // uncovered so far. It moves in the same left-to-right direction the stroke
    // trim used to, which is what makes the two halves read as one stream.
    final startX = fromInner ? innerX : outerX;
    final headX = startX + ((fromInner ? outerX : innerX) - startX) * reveal;

    final wiped = reveal >= 1
        ? ribbon
        : Path.combine(
            PathOperation.intersect,
            ribbon,
            Path()..addRect(
              Rect.fromLTRB(
                math.min(startX, headX),
                ribbon.getBounds().top,
                math.max(startX, headX),
                ribbon.getBounds().bottom,
              ),
            ),
          );
    canvas.drawPath(wiped, Paint()..shader = gradient);
  }

  /// The closed outline of one node's ribbon.
  ///
  /// Both edges come from [_strand], so the shape follows exactly the curve a
  /// single hairline would — the ribbon is just that curve given its full
  /// breadth. The ends are vertical, matching the flat cuts at the label column
  /// and the state bar.
  Path _ribbonPath(_Band outer, _Band inner, double outerX, double innerX) {
    final top = _strand(0, outer, inner, outerX, innerX);
    final bottom = _strand(1, outer, inner, outerX, innerX);
    return Path()
      ..moveTo(top.p0.dx, top.p0.dy)
      ..cubicTo(
        top.c1.dx,
        top.c1.dy,
        top.c2.dx,
        top.c2.dy,
        top.p3.dx,
        top.p3.dy,
      )
      ..lineTo(bottom.p3.dx, bottom.p3.dy)
      ..cubicTo(
        bottom.c2.dx,
        bottom.c2.dy,
        bottom.c1.dx,
        bottom.c1.dy,
        bottom.p0.dx,
        bottom.p0.dy,
      )
      ..close();
  }

  _Strand _strand(
    double f,
    _Band outer,
    _Band inner,
    double outerX,
    double innerX,
  ) {
    final outerY = outer.center + (f - 0.5) * outer.thickness;
    final innerY = inner.center + (f - 0.5) * inner.thickness;
    final dx = innerX - outerX;
    return _Strand(
      p0: Offset(outerX, outerY),
      c1: Offset(outerX + dx * 0.45, outerY),
      c2: Offset(innerX - dx * 0.45, innerY),
      p3: Offset(innerX, innerY),
    );
  }

  @override
  bool shouldRepaint(_FlowPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.left != left ||
      oldDelegate.right != right ||
      oldDelegate.phases != phases ||
      oldDelegate.rampContinues != rampContinues ||
      oldDelegate.hubRadius != hubRadius ||
      oldDelegate.leftStrandColor != leftStrandColor ||
      oldDelegate.rightStrandColor != rightStrandColor ||
      oldDelegate.stateColor != stateColor;
}

/// The third hop of [FlowRightSide.all]: providers → models.
///
/// A two-column flow in its own right, drawn beside the hub so the chain is four
/// real stages laid out in a row instead of providers annotated on top of the
/// hub's fan. Unlike the hub hop, its ribbons are weighted by the actual
/// provider/model pairs: a model served by two providers receives two ribbons
/// that stack flush inside its band. Both columns are fully consumed because the
/// link inventory balances by construction.
class _LinkPainter extends CustomPainter {
  /// Provider bands, matching the provider label column on the left.
  final List<_Band> providers;

  /// Model bands, matching the model label column on the right.
  final List<_Band> models;

  final List<_LinkBundle> links;
  final Color color;

  final double progress;

  /// Where the hop starts, as a fraction of the width. The provider column sits
  /// two-thirds of the way along the chain; the flat views leave it at the left.
  final double originFraction;

  const _LinkPainter({
    required this.providers,
    required this.models,
    required this.links,
    required this.color,
    required this.progress,
    this.originFraction = 0.0,
  });

  /// Opacity ramp across the hop. It starts at exactly the alpha the hub's fan
  /// finished on, then carries the flow to full strength at the models, so the
  /// two segments read as one continuous stream.
  static const _startAlpha = _FlowPainter._outboundMidAlpha;
  static const _endAlpha = _FlowPainter._outboundEndAlpha;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || links.isEmpty) return;
    // Only start once the hub has finished fanning into the providers, so the
    // chain still reads as one left-to-right stream.
    // Always the third hop of three: the model hop follows the hub's fan.
    final reveal = TokenFlowAnimation.reveal(progress, 2, 3);
    if (reveal <= 0) return;

    // Which links leave each provider, and which arrive at each model, so the
    // slices inside a band can be packed in order without overlapping.
    final outTotals = List<int>.filled(providers.length, 0);
    final inTotals = List<int>.filled(models.length, 0);
    for (final link in links) {
      outTotals[link.from] += link.tokens;
      inTotals[link.to] += link.tokens;
    }

    final outUsed = List<int>.filled(providers.length, 0);
    final inUsed = List<int>.filled(models.length, 0);

    final fromX = size.width * originFraction;
    final gradient = LinearGradient(
      colors: [
        color.withValues(alpha: _startAlpha),
        color.withValues(alpha: _endAlpha),
      ],
    ).createShader(Rect.fromLTRB(fromX, 0, size.width, 1));

    // Wipe left to right: clip once and draw every ribbon inside the clip,
    // rather than intersecting each path with a moving rectangle.
    canvas.save();
    if (reveal < 1) {
      canvas.clipRect(
        Rect.fromLTWH(fromX, 0, (size.width - fromX) * reveal, size.height),
      );
    }

    for (final link in links) {
      final from = providers[link.from];
      final to = models[link.to];

      // The link's slice of its provider's band, then of its model's band.
      final fromThickness = outTotals[link.from] > 0
          ? from.thickness * link.tokens / outTotals[link.from]
          : 0.0;
      final toThickness = inTotals[link.to] > 0
          ? to.thickness * link.tokens / inTotals[link.to]
          : 0.0;
      final fromTop =
          from.center -
          from.thickness / 2 +
          (outTotals[link.from] > 0
              ? from.thickness * outUsed[link.from] / outTotals[link.from]
              : 0.0);
      final toTop =
          to.center -
          to.thickness / 2 +
          (inTotals[link.to] > 0
              ? to.thickness * inUsed[link.to] / inTotals[link.to]
              : 0.0);
      outUsed[link.from] += link.tokens;
      inUsed[link.to] += link.tokens;

      final fromX = size.width * originFraction;
      canvas.drawPath(
        _ribbon(fromTop, fromThickness, toTop, toThickness, fromX, size.width),
        Paint()..shader = gradient,
      );
    }

    canvas.restore();
  }

  /// One ribbon from a slice of the provider column to a slice of the model
  /// column.
  Path _ribbon(
    double fromTop,
    double fromThickness,
    double toTop,
    double toThickness,
    double fromX,
    double toX,
  ) {
    final top = _edge(
      0,
      fromTop,
      fromThickness,
      toTop,
      toThickness,
      fromX,
      toX,
    );
    final bottom = _edge(
      1,
      fromTop,
      fromThickness,
      toTop,
      toThickness,
      fromX,
      toX,
    );
    return Path()
      ..moveTo(top.p0.dx, top.p0.dy)
      ..cubicTo(
        top.c1.dx,
        top.c1.dy,
        top.c2.dx,
        top.c2.dy,
        top.p3.dx,
        top.p3.dy,
      )
      ..lineTo(bottom.p3.dx, bottom.p3.dy)
      ..cubicTo(
        bottom.c2.dx,
        bottom.c2.dy,
        bottom.c1.dx,
        bottom.c1.dy,
        bottom.p0.dx,
        bottom.p0.dy,
      )
      ..close();
  }

  _Strand _edge(
    double f,
    double fromTop,
    double fromThickness,
    double toTop,
    double toThickness,
    double fromX,
    double toX,
  ) {
    final fromY = fromTop + f * fromThickness;
    final toY = toTop + f * toThickness;
    final dx = toX - fromX;
    return _Strand(
      p0: Offset(fromX, fromY),
      c1: Offset(fromX + dx * 0.45, fromY),
      c2: Offset(toX - dx * 0.45, toY),
      p3: Offset(toX, toY),
    );
  }

  @override
  bool shouldRepaint(_LinkPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.providers != providers ||
      oldDelegate.models != models ||
      oldDelegate.links != links;
}

/// The short vertical bars that mark the provider stage.
///
/// The provider stage's state bar.
///
/// One continuous vertical line spanning the provider bands, exactly like the
/// hub's bar: the stage is a single node that traffic passes through, not a
/// stack of separate little nodes. It grows with the provider hop, so the line
/// arrives with the flow instead of blinking into existence.
class _ProviderStateLine extends CustomPainter {
  final List<_Band> bands;

  /// The x of the stage, in the painter's own coordinates.
  final double x;

  final double width;
  final Color color;
  final double progress;

  const _ProviderStateLine({
    required this.bands,
    required this.x,
    required this.width,
    required this.color,
    this.progress = 1,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty || bands.isEmpty) return;
    // The bars arrive with the provider hop, growing out from the middle as the
    // flow reaches them.
    final reveal = TokenFlowAnimation.reveal(progress, 2, 3);
    if (reveal <= 0) return;

    final paint = Paint()..color = color;
    // One bar per provider, on that provider's own band. A single spine implied
    // the providers were one node; each is its own stage stop.
    //
    // The bar is exactly as tall as the band it marks — any overhang makes it
    // poke out past the ribbon it is supposed to sit level with.
    for (final band in bands) {
      final height = band.thickness * reveal;
      if (height <= 0) continue;
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          Rect.fromCenter(
            center: Offset(x, band.center),
            width: width,
            height: height,
          ),
          Radius.circular(width / 2),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_ProviderStateLine oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.bands != bands ||
      oldDelegate.x != x ||
      oldDelegate.color != color;
}

/// One provider → model link, as band indices plus the tokens it carried.
///
/// The tokens are what make the ribbon's width real: a pair that handled twice
/// the traffic gets twice the slice of both bands.
class _LinkBundle {
  final int from;
  final int to;
  final int tokens;

  const _LinkBundle({
    required this.from,
    required this.to,
    required this.tokens,
  });
}

/// Cubic control points for one edge of a bundle's ribbon.
class _Strand {
  final Offset p0;
  final Offset c1;
  final Offset c2;
  final Offset p3;

  const _Strand({
    required this.p0,
    required this.c1,
    required this.c2,
    required this.p3,
  });
}
