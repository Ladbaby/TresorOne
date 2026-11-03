import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/theme.dart';
import '../models/usage_stats.dart';
import '../providers/window_visible_provider.dart';
import '../utils/number_format.dart';
import 'model_icon.dart';

/// Sankey-style overview of where the range's traffic comes from and where it
/// goes.
///
/// Left column: the client IPs that called the gateway. Middle: the TresorOne
/// hub. Right column: the downstreams those requests were routed to. Each node
/// gets a bundle of hairlines whose thickness is proportional to its token
/// share — the "power usage" reading, i.e. it answers "who is spending tokens,
/// and on what" in one glance.
///
/// The daemon's stats payload aggregates IPs and downstreams independently, so
/// the two sides are not request-paired: each bundle is that node's own traffic
/// converging into (or fanning out of) the hub.
class TokenFlowGraph extends ConsumerWidget {
  final UsageStats stats;

  /// How many nodes each side shows before the rest are folded into "Other".
  final int maxNodes;

  const TokenFlowGraph({super.key, required this.stats, this.maxNodes = 5});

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
      for (final p in stats.providers)
        _FlowNode(
          label: p.name,
          iconId: p.name,
          tokens: p.totalTokens,
          requests: p.requestCount,
        ),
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
          return SizedBox(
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
                              (progress) => CustomPaint(
                                painter: _FlowPainter(
                                  left: leftBands,
                                  right: rightBands,
                                  hubRadius: hubRadius,
                                  // Inbound traffic is drawn as ink and outbound
                                  // as the accent, so whose traffic it is reads
                                  // at a glance without a legend. The alphas are
                                  // tuned so both sides carry the same visual
                                  // weight against the card, even though accent
                                  // is a far lighter hue than onSurface.
                                  leftStrandColor: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.34),
                                  rightStrandColor: context.accent.withValues(
                                    alpha: 0.24,
                                  ),
                                  leftMarkerColor: theme.colorScheme.onSurface
                                      .withValues(alpha: 0.8),
                                  rightMarkerColor: context.accent,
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
    return Stack(
      clipBehavior: Clip.none,
      children: [
        for (var i = 0; i < nodes.length; i++)
          Positioned(
            left: 0,
            right: 0,
            height: _labelHeight,
            top: (bands[i].center - _labelHeight / 2).clamp(
              0.0,
              math.max(0.0, height - _labelHeight),
            ),
            child: _FlowLabel(node: nodes[i], alignRight: alignRight),
          ),
      ],
    );
  }

  /// Entry animation: bundles grow out from their node once, then stay put.
  Widget _animated(bool animate, Widget Function(double progress) builder) {
    if (!animate) return builder(1);
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: const Duration(milliseconds: 600),
      curve: Curves.easeOutCubic,
      builder: (context, value, _) => builder(value),
    );
  }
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

/// Lay out one side of the graph.
///
/// Each node's bundle is centred on the middle of the slice its token share
/// would give it, so ribbon thickness reads as traffic. Labels are then
/// relaxed top-down so two captions never overlap when one node dominates;
/// if that relaxation cannot fit, the side falls back to an even spread
/// instead of letting the last label run off the bottom.
List<_Band> _layoutBands(List<int> tokens, double height) {
  if (tokens.isEmpty) return const [];
  final total = tokens.fold<int>(0, (sum, t) => sum + t);

  // Ideal centres: the middle of each node's proportional slice.
  final ideal = <double>[];
  var cumulative = 0.0;
  for (final t in tokens) {
    final share = total <= 0 ? 1 / tokens.length : t / total;
    ideal.add((cumulative + share / 2) * height);
    cumulative += share;
  }

  // Relax top-down: a label may never start before the previous one ended.
  final relaxed = <double>[];
  for (var i = 0; i < ideal.length; i++) {
    relaxed.add(
      i == 0 ? ideal[i] : math.max(ideal[i], relaxed[i - 1] + _labelHeight),
    );
  }

  final span = relaxed.last - relaxed.first + _labelHeight;
  final List<double> centers;
  if (span > height) {
    // Skewed enough that relaxation overflows. Even spread keeps every caption
    // readable; the bundles' varying thickness still carries the proportions.
    final step = height / (tokens.length + 1);
    centers = [for (var i = 0; i < tokens.length; i++) step * (i + 1)];
  } else {
    // Centre the relaxed stack inside the available height.
    final shift = (height - span) / 2 - (relaxed.first - _labelHeight / 2);
    centers = [for (final c in relaxed) c + shift];
  }

  return [
    for (var i = 0; i < tokens.length; i++)
      _Band(
        centers[i],
        // Thin bundles only stack into a readable band up to a point; past that
        // the extra height would just smear the hairlines together.
        math.min(
          _labelHeight,
          math.max(
            8.0,
            (total <= 0 ? 1 / tokens.length : tokens[i] / total) * height * 0.7,
          ),
        ),
      ),
  ];
}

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

class _FlowPainter extends CustomPainter {
  final List<_Band> left;
  final List<_Band> right;
  final double hubRadius;
  final Color leftStrandColor;
  final Color rightStrandColor;
  final Color leftMarkerColor;
  final Color rightMarkerColor;
  final Color stateColor;
  final Color guideColor;
  final double progress;

  const _FlowPainter({
    required this.left,
    required this.right,
    required this.hubRadius,
    required this.leftStrandColor,
    required this.rightStrandColor,
    required this.leftMarkerColor,
    required this.rightMarkerColor,
    required this.stateColor,
    required this.guideColor,
    required this.progress,
  });

  /// Where along a strand a travelling marker sits (0 = label side, 1 = hub).
  static const _markerT = [0.26, 0.5, 0.74];

  /// Width of the Sankey "state" bar standing where the two flows meet.
  static const _stateWidth = 3.0;

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final hubX = size.width / 2;
    final hubY = size.height / 2;

    // Both sides must pass through the *same* band, or the conjunction reads as
    // two flows of different sizes meeting at a seam. One shared height is
    // resolved first, and both sides are scaled into it.
    final trunkHeight = _trunkHeight(left, right, size.height);
    final leftTrunk = _trunk(left, hubY, trunkHeight);
    final rightTrunk = _trunk(right, hubY, trunkHeight);

    // Everything here is masked out of the hub's disc. Cutting the strands at a
    // fixed x instead would leave a straight vertical edge behind the logo,
    // which reads as a rectangular hole punched through the flow. Clipping to
    // the circle lets the ribbons run right up to the ring and stop against its
    // silhouette, the way the reference chart's flows disappear behind its hub.
    canvas.saveLayer(Offset.zero & size, Paint());
    final hubHole = Path()
      ..addOval(
        Rect.fromCircle(
          center: Offset(hubX, hubY),
          radius: hubRadius + _hubClearance,
        ),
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
        color: leftStrandColor,
        markerColor: leftMarkerColor,
        seed: i,
      );
    }
    for (var i = 0; i < right.length; i++) {
      _paintBundle(
        canvas,
        outer: right[i],
        inner: rightTrunk[i],
        outerX: size.width,
        innerX: hubX,
        color: rightStrandColor,
        markerColor: rightMarkerColor,
        seed: i + 11,
      );
    }

    _paintState(canvas, hubX, trunkHeight, size.height);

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
  static double _trunkHeight(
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
  static List<_Band> _trunk(List<_Band> bands, double hubY, double height) {
    if (bands.isEmpty) return const [];
    final sum = _sumThickness(bands);
    // Stretch and squeeze alike: both sides must fill the shared band exactly,
    // or their edges will not meet.
    final scale = sum > 0 ? height / sum : 1.0;
    var y = hubY - height / 2;
    final out = <_Band>[];
    for (final band in bands) {
      final thickness = band.thickness * scale;
      out.add(_Band(y + thickness / 2, thickness));
      y += thickness;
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

  /// Draws one node's bundle: a fan of hairlines from its band on the label
  /// side into its slice of the hub trunk, plus travelling square markers.
  void _paintBundle(
    Canvas canvas, {
    required _Band outer,
    required _Band inner,
    required double outerX,
    required double innerX,
    required Color color,
    required Color markerColor,
    required int seed,
  }) {
    final strands = (outer.thickness / 2.5).clamp(5, 22).round();
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = color;
    final marker = Paint()..color = markerColor.withValues(alpha: 0.85);

    for (var i = 0; i < strands; i++) {
      // Spread across the bundle's thickness on both ends, so the strands enter
      // the trunk side by side rather than piling onto one line.
      final f = strands == 1 ? 0.5 : i / (strands - 1);
      final strand = _strand(f, outer, inner, outerX, innerX);
      canvas.drawPath(_trim(strand.path, progress), stroke);
    }

    // Three markers per bundle, each on a different strand and at a jittered
    // position along it, so neighbouring bundles never form a neat vertical
    // row of squares across the graph.
    for (var k = 0; k < _markerT.length; k++) {
      final t = (_markerT[k] + seed * 0.037 + k * 0.011) % 0.92 + 0.04;
      if (t > progress) continue;
      final f = strands == 1
          ? 0.5
          : ((seed * 7 + k * 5) % strands) / (strands - 1);
      final strand = _strand(f, outer, inner, outerX, innerX);
      canvas.drawRect(
        Rect.fromCenter(
          center: _cubicPoint(strand, t),
          width: 4.5,
          height: 4.5,
        ),
        marker,
      );
    }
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

  static Offset _cubicPoint(_Strand s, double t) {
    final mt = 1 - t;
    return s.p0 * (mt * mt * mt) +
        s.c1 * (3 * mt * mt * t) +
        s.c2 * (3 * mt * t * t) +
        s.p3 * (t * t * t);
  }

  static Path _trim(Path path, double progress) {
    if (progress >= 1) return path;
    final out = Path();
    for (final metric in path.computeMetrics()) {
      out.addPath(metric.extractPath(0, metric.length * progress), Offset.zero);
    }
    return out;
  }

  @override
  bool shouldRepaint(_FlowPainter oldDelegate) =>
      oldDelegate.progress != progress ||
      oldDelegate.left != left ||
      oldDelegate.right != right ||
      oldDelegate.hubRadius != hubRadius ||
      oldDelegate.leftStrandColor != leftStrandColor ||
      oldDelegate.rightStrandColor != rightStrandColor ||
      oldDelegate.leftMarkerColor != leftMarkerColor ||
      oldDelegate.rightMarkerColor != rightMarkerColor ||
      oldDelegate.stateColor != stateColor;
}

/// Cubic control points for one hairline of a bundle.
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

  Path get path => Path()
    ..moveTo(p0.dx, p0.dy)
    ..cubicTo(c1.dx, c1.dy, c2.dx, c2.dy, p3.dx, p3.dy);
}
