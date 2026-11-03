import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/usage_stats.dart';
import '../providers/window_visible_provider.dart';
import '../utils/number_format.dart';
import 'model_icon.dart';

/// What the right-hand column of [TokenFlowGraph] lists.
///
/// The left column is always the client IPs; this picks which dimension of the
/// daemon's stats payload fills the outbound side.
enum FlowRightSide {
  /// Models the traffic was routed to.
  models,

  /// Downstreams the requests were sent to.
  providers,
}

/// Sankey-style overview of where the range's traffic comes from and where it
/// goes.
///
/// Left column: the client IPs that called the gateway. Middle: the TresorOne
/// hub. Right column: either the models the traffic was routed to or the
/// downstreams it was sent to, per [rightSide]. Each node gets a ribbon whose
/// thickness is proportional to its token share — the "power usage" reading,
/// i.e. it answers "who is spending tokens, and on what" in one glance.
///
/// The daemon's stats payload aggregates each dimension independently, so the
/// two sides are not request-paired: each ribbon is that node's own traffic
/// converging into (or fanning out of) the hub.
class TokenFlowGraph extends ConsumerWidget {
  final UsageStats stats;

  /// Which dimension fills the outbound (right) column.
  final FlowRightSide rightSide;

  /// How many nodes each side shows before the rest are folded into "Other".
  final int maxNodes;

  const TokenFlowGraph({
    super.key,
    required this.stats,
    this.rightSide = FlowRightSide.models,
    this.maxNodes = 5,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final decoration = BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(12),
    );

    final left = _aggregate([
      for (final ip in stats.ips)
        _FlowNode(
          label: ip.clientIp,
          tokens: ip.totalTokens,
          requests: ip.requestCount,
        ),
    ]);
    final right = _aggregate([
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
              iconId: p.name,
              tokens: p.totalTokens,
              requests: p.requestCount,
            ),
        ],
      })
        node,
    ]);

    if (left.isEmpty && right.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(24),
        decoration: decoration,
        child: Center(
          child: Text(
            'No traffic in this range.',
            style: theme.textTheme.bodyMedium,
          ),
        ),
      );
    }

    // Animations are paused while the window is hidden/unfocused, matching the
    // convention the rest of the Dashboard follows.
    final animate = ref.read(windowActiveProvider);
    // One slot per node, never tighter than a label so captions cannot collide.
    final height = math.max(200.0, math.max(left.length, right.length) * 50.0);
    final leftBands = _layoutBands([for (final n in left) n.tokens], height);
    final rightBands = _layoutBands([for (final n in right) n.tokens], height);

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
          // eating the ribbons' space.
          const minCenterWidth = 150.0;
          final labelWidth = ((width - _labelGap * 2 - minCenterWidth) / 2)
              .clamp(76.0, 168.0);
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
                      child: _labels(context, left, leftBands, height, true),
                    ),
                    const SizedBox(width: _labelGap),
                    Expanded(
                      child: LayoutBuilder(
                        builder: (context, inner) {
                          final centerWidth = inner.maxWidth.isFinite
                              ? inner.maxWidth
                              : 280.0;
                          final hubRadius = math.min(28.0, width * 0.1);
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
                                      // Inbound traffic is drawn as ink and
                                      // outbound as the accent, so whose traffic
                                      // it is reads at a glance without a legend.
                                      // These are fully opaque: the painter
                                      // applies the per-side opacity ramp along
                                      // each strand, so the flow tightens into
                                      // the hub and relaxes back out of it.
                                      leftStrandColor:
                                          theme.colorScheme.onSurface,
                                      rightStrandColor: context.accent,
                                      stateColor: context.accent,
                                      guideColor: theme.colorScheme.onSurface
                                          .withValues(alpha: 0.14),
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
                                  tooltip:
                                      'TresorOne\n'
                                      '${formatCompactTokenCount(stats.total.totalTokens)} tokens · '
                                      '${formatCompactTokenCount(stats.total.requests)} requests',
                                ),
                              ),
                              // The single figure the whole graph adds up to,
                              // hung just under the solid state bar. That bar is
                              // the node the inbound traffic lands on, so the
                              // total reads as its label rather than as a caption
                              // floating below the dashed axis.
                              Positioned(
                                left: 0,
                                right: 0,
                                top: math.min(
                                  hubY +
                                      _FlowPainter.trunkHeight(
                                            leftBands,
                                            rightBands,
                                            height,
                                          ) /
                                          2 +
                                      6,
                                  height - _totalCaptionHeight,
                                ),
                                child: IgnorePointer(
                                  child: SizedBox(
                                    height: _totalCaptionHeight,
                                    child: Text(
                                      formatCompactTokenCount(
                                        stats.total.totalTokens,
                                      ),
                                      textAlign: TextAlign.center,
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: theme
                                                .colorScheme
                                                .onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          );
                        },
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
            ],
          );
        },
      ),
    );
  }

  /// Sort by traffic, keep the loudest [maxNodes] nodes, fold the tail into a
  /// single muted "Other" bundle so the graph stays readable.
  List<_FlowNode> _aggregate(List<_FlowNode> nodes) {
    final sorted = nodes.toList()..sort((a, b) => b.tokens.compareTo(a.tokens));
    if (sorted.length <= maxNodes) return sorted;
    final kept = sorted.take(math.max(1, maxNodes - 1)).toList();
    final rest = sorted.skip(kept.length);
    kept.add(
      _FlowNode(
        label: 'Other',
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
    bool alignRight,
  ) {
    // Captions are a fixed [_labelHeight] tall, so two of them collide whenever
    // their centres end up closer than that. Bands are already laid out with
    // that in mind, but pin the result anyway: a layout that had to compress
    // the graph must never make two names overlap.
    final limit = math.max(0.0, height - _labelHeight);
    final tops = <double>[];
    var floor = 0.0;
    for (final band in bands) {
      final top = math.max(
        math.min(band.center - _labelHeight / 2, limit),
        floor,
      );
      tops.add(top);
      floor = top + _labelHeight;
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
            child: _FlowLabel(node: nodes[i], alignRight: alignRight),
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
    Widget Function(double progress) builder,
  ) {
    if (!animate) return builder(1);
    return _FlowEntryAnimation(
      signature: _signature(left, right),
      builder: builder,
    );
  }

  /// Identifies what the graph is currently drawing.
  ///
  /// [UsageStats] has no value equality, so a plain `identical` check treated
  /// every poll response as new data. Comparing the rendered nodes instead means
  /// a refresh only replays the animation when something on screen really moved.
  String _signature(List<_FlowNode> left, List<_FlowNode> right) => [
    rightSide.name,
    for (final n in left) '${n.label}:${n.tokens}',
    '|',
    for (final n in right) '${n.label}:${n.tokens}',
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

/// One node on either side of the graph.
class _FlowNode {
  final String label;

  /// Model / provider id used to resolve the leading [ModelIcon]. `null` for
  /// client IPs (they get a generic device glyph) and for "Other".
  final String? iconId;
  final int tokens;
  final int requests;
  final bool muted;

  const _FlowNode({
    required this.label,
    this.iconId,
    required this.tokens,
    required this.requests,
    this.muted = false,
  });
}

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

/// Height reserved for the total-tokens caption under the state bar.
const double _totalCaptionHeight = 16.0;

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

  // Thickness does not depend on where a bundle sits, so resolve it first: the
  // gaps below are sized from it.
  final thickness = [
    for (var i = 0; i < count; i++) _thicknessFor(shareOf(i), height),
  ];

  // Centre-to-centre distance two neighbours need: room for both captions and
  // both bundles, plus breathing space.
  double gapBetween(int a, int b) =>
      _bandGap + math.max(_labelHeight, (thickness[a] + thickness[b]) / 2);

  // Ideal centres: the middle of each node's proportional slice.
  final ideal = <double>[];
  var cumulative = 0.0;
  for (var i = 0; i < count; i++) {
    ideal.add((cumulative + shareOf(i) / 2) * height);
    cumulative += shareOf(i);
  }

  // Relax top-down: a bundle may never start before the previous one ended.
  final relaxed = <double>[];
  for (var i = 0; i < count; i++) {
    relaxed.add(
      i == 0
          ? ideal[i]
          : math.max(ideal[i], relaxed[i - 1] + gapBetween(i - 1, i)),
    );
  }

  // Space the relaxed stack occupies, counting the outer half-bundles.
  final needed = relaxed.last - relaxed.first + _labelHeight;
  if (needed <= height) {
    // Centre the relaxed stack inside the available height.
    final shift = (height - needed) / 2 - (relaxed.first - _labelHeight / 2);
    return [
      for (var i = 0; i < count; i++) _Band(relaxed[i] + shift, thickness[i]),
    ];
  }

  // Too tight for the ideal positions. Spread evenly over the full height and
  // thin the bundles to whatever room that leaves, so neighbours stay visually
  // separate instead of the tail running off the bottom.
  final step = (height - _labelHeight) / math.max(1, count - 1);
  final top = height / 2 - step * (count - 1) / 2;
  final cap = math.max(2.0, step - _bandGap);
  return [
    for (var i = 0; i < count; i++)
      _Band(top + step * i, math.min(thickness[i], cap)),
  ];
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

  const _FlowLabel({required this.node, required this.alignRight});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurface.withValues(alpha: 0.5);

    final icon = node.iconId != null
        ? ModelIcon(modelId: node.iconId!, size: 18)
        : node.muted
        ? null
        : Icon(
            Icons.laptop_mac_outlined,
            size: 16,
            color: theme.colorScheme.onSurface.withValues(alpha: 0.35),
          );

    return Tooltip(
      message:
          '${node.label}\n'
          '${formatCompactTokenCount(node.tokens)} tokens · '
          '${node.requests} request${node.requests == 1 ? '' : 's'}',
      child: Row(
        mainAxisAlignment: alignRight
            ? MainAxisAlignment.end
            : MainAxisAlignment.start,
        children: [
          if (!alignRight && icon != null) ...[icon, const SizedBox(width: 8)],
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
                  ),
                ),
                Text(
                  formatCompactTokenCount(node.tokens),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: muted,
                    letterSpacing: 0,
                  ),
                ),
              ],
            ),
          ),
          if (alignRight && icon != null) ...[const SizedBox(width: 8), icon],
        ],
      ),
    );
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
  static double inboundReveal(double progress) =>
      _work(progress).clamp(0.0, 1.0);

  /// How much of the outbound (right) half is drawn at [progress] (0..1).
  ///
  /// Stays at 0 until the inbound half has fully arrived, i.e. until [_work]
  /// has accumulated its first whole unit.
  static double outboundReveal(double progress) =>
      (_work(progress) - 1).clamp(0.0, 1.0);

  /// Total work accumulated by [progress], in halves (2 = animation complete).
  ///
  /// The rate starts at its peak and decays linearly to zero, so the flow is
  /// fastest on the first IP and settles as it reaches the last downstream.
  /// Integrating `rate(p) = 4 * (1 - p)` over 0..1 gives
  /// `2 * (1 - (1 - p)²)`, which is exactly 2 units at the end — one per half.
  static double _work(double progress) {
    final p = progress.clamp(0.0, 1.0);
    return 2 * (1 - (1 - p) * (1 - p));
  }
}

class _FlowPainter extends CustomPainter {
  final List<_Band> left;
  final List<_Band> right;
  final double hubRadius;

  /// Opaque base colours for each side. Their opacity is applied per-pixel by
  /// the strand gradients, not baked in here.
  final Color leftStrandColor;
  final Color rightStrandColor;
  final Color stateColor;
  final Color guideColor;
  final double progress;

  const _FlowPainter({
    required this.left,
    required this.right,
    required this.hubRadius,
    required this.leftStrandColor,
    required this.rightStrandColor,
    required this.stateColor,
    required this.guideColor,
    required this.progress,
  });

  /// Width of the Sankey "state" bar standing where the two flows meet.
  static const _stateWidth = 3.0;

  /// Opacity ramp of the inbound (left) strands, left to right: faint at the
  /// client IPs, firmest where they reach the hub.
  static const _inboundStartAlpha = 0.35;
  static const _inboundEndAlpha = 0.1;

  /// Opacity ramp of the outbound (right) strands, left to right: it picks up at
  /// the hub where the inbound flow landed, then fades towards the downstreams.
  static const _outboundStartAlpha = 0.1;
  static const _outboundEndAlpha = 0.35;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final hubX = size.width / 2;
    final hubY = size.height / 2;
    final hubCenter = Offset(hubX, hubY);

    // Both sides must pass through the *same* band, or the conjunction reads as
    // two flows of different sizes meeting at a seam. One shared height is
    // resolved first, and both sides are scaled into it.
    final trunkHeight = _FlowPainter.trunkHeight(left, right, size.height);
    final leftTrunk = _trunk(left, hubY, trunkHeight);
    final rightTrunk = _trunk(right, hubY, trunkHeight);

    // Staged reveal, both halves growing left to right.
    final inboundReveal = TokenFlowAnimation.inboundReveal(progress);
    final outboundReveal = TokenFlowAnimation.outboundReveal(progress);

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
    for (var i = 0; i < right.length; i++) {
      _paintBundle(
        canvas,
        outer: right[i],
        inner: rightTrunk[i],
        outerX: size.width,
        innerX: hubX,
        gradient: _strandGradient(
          outerX: hubX,
          innerX: size.width,
          from: _outboundStartAlpha,
          to: _outboundEndAlpha,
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

  static double _sumThickness(List<_Band> bands) =>
      bands.fold<double>(0, (total, band) => total + band.thickness);

  /// Height of the single band both sides pass through the hub.
  ///
  /// Both sides are scaled into *this* height, so the conjunction presents one
  /// clean edge instead of the taller side overhanging the shorter one — the two
  /// flows line up exactly at the state bar.
  ///
  /// The height is at least half the graph, which is what stops the middle from
  /// pinching to a nub behind the icon: the ribbons keep most of their vertical
  /// extent as they converge, and the state bar reads as a proper Sankey node.
  static double trunkHeight(
    List<_Band> left,
    List<_Band> right,
    double canvasHeight,
  ) {
    final natural = math.max(_sumThickness(left), _sumThickness(right));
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
    if (bands.isEmpty) return const [];
    final sum = _sumThickness(bands);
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
  /// so the two ramps meet at the same 0.5 alpha on either side of the state bar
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
      oldDelegate.hubRadius != hubRadius ||
      oldDelegate.leftStrandColor != leftStrandColor ||
      oldDelegate.rightStrandColor != rightStrandColor ||
      oldDelegate.stateColor != stateColor;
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
