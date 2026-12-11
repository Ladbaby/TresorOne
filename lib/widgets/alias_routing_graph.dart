import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/fonts.dart';
import '../core/theme.dart';
import '../l10n/l10n.dart';
import '../models/alias.dart';
import 'alias_group_widgets.dart';
import 'alias_option_card.dart';

// ---------------------------------------------------------------------------
// Geometry constants
//
// Traced from `assets/images/alias_routing.svg`, which is the visual spec for
// every routing mode: pill (150x30, rx 15) on the left, provider cards
// (216x58, rx 10) stacked on the right, cubic-bezier edges with 8x8 arrow
// heads. The node is taller here because it carries the option card's own
// provider line as well as the footer row the graph adds.
// ---------------------------------------------------------------------------

/// Alias pill width. The SVG's 150 px assumed a hand-placed 12 pt label; a
/// longest-common model id ("claude-sonnet-4-5") needs the extra room.
const double kAliasPillWidth = 168;
const double kAliasPillHeight = 30;
const double kAliasMinPillWidth = 96;
const double kAliasNodeWidth = 216;
const double kAliasMinNodeWidth = 132;

/// Option node height: two text rows, the footer the graph adds (the activate
/// dot or the priority arrows), and the card's padding and border. Sized to the
/// tallest footer so every node keeps one height regardless of route mode.
const double kAliasNodeHeight = 104;
const double kAliasNodeGap = 34;
const double kAliasPillToNode = 56;
const double kAliasArrowLength = 7;
const double kAliasGraphPad = 16;

/// Bottom clearance for the floating action button, which overlaps the body.
const double kAliasGraphBottomInset = 80;

/// How a single edge should read.
enum AliasEdgeKind {
  /// A request can travel this route right now (the active option in
  /// `default` mode, every option in `load_balance`, the first option in
  /// `fallback`).
  taken,

  /// A route that exists but will not be chosen automatically.
  candidate,

  /// A failed attempt that hands over to the next option (`fallback` only).
  failed,
}

/// One pill → node edge.
@immutable
class AliasRoutingEdge {
  /// Leaves the pill's right edge.
  final Offset start;

  /// Meets the node's left edge.
  final Offset end;
  final int optionIndex;
  final AliasEdgeKind kind;
  final Color color;
  final bool arrow;
  final bool dashed;

  const AliasRoutingEdge({
    required this.start,
    required this.end,
    required this.optionIndex,
    required this.kind,
    required this.color,
    this.arrow = true,
    this.dashed = false,
  });

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is AliasRoutingEdge &&
        other.start == start &&
        other.end == end &&
        other.optionIndex == optionIndex &&
        other.kind == kind &&
        other.color == color &&
        other.arrow == arrow &&
        other.dashed == dashed;
  }

  @override
  int get hashCode =>
      Object.hash(start, end, optionIndex, kind, color, arrow, dashed);
}

/// A `fallback` hand-over: option `i` failed, so the next attempt is `i + 1`.
@immutable
class AliasFailLink {
  final Offset start;
  final Offset end;
  const AliasFailLink(this.start, this.end);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AliasFailLink && other.start == start && other.end == end);

  @override
  int get hashCode => Object.hash(start, end);
}

/// Everything the graph needs to draw itself, computed once per layout.
///
/// The [Positioned] children and [AliasRoutingPainter] both read this struct,
/// so a node's on-screen rect and the edge that points at it can never
/// disagree — there is no second layout pass and no duplicated magic number.
@immutable
class AliasRoutingGeometry {
  final Size canvas;
  final Rect pill;
  final List<Rect> nodes;
  final List<AliasRoutingEdge> edges;
  final List<AliasFailLink> failLinks;

  /// Top of the announced-name chips hanging under the pill.
  final double namesTop;

  /// Width available to those chips: the gutter between the pill and the node
  /// column, so a long announced name wraps instead of overflowing.
  final double namesWidth;
  final double nodeHeight;
  final double scale;

  const AliasRoutingGeometry({
    required this.canvas,
    required this.pill,
    required this.nodes,
    required this.edges,
    required this.failLinks,
    required this.namesTop,
    required this.namesWidth,
    required this.nodeHeight,
    required this.scale,
  });
}

/// Three distinguishable edge colors for `load_balance`, derived from the
/// theme accent.
///
/// Hue rotation rather than `colorScheme.secondary`/`tertiary`: under
/// `DynamicSchemeVariant.vibrant` (a saved setting older builds still select)
/// those roles can collapse onto `primary`, which would paint every route the
/// same color and make the fan unreadable.
List<Color> aliasEdgePalette(Color accent, Brightness brightness) {
  final hsl = HSLColor.fromColor(accent);
  final lightness = brightness == Brightness.dark
      ? 0.72
      : hsl.lightness.clamp(0.3, 0.5);
  // A rigid +50 / -60 rotation, not three hand-picked hues: it keeps a
  // consistent 50-degree minimum separation for *any* seed color, so a user who
  // swaps the accent keeps three readable routes. The neighbouring hue (a
  // violet step) and the opposite-through-teal one are what keep blue / purple
  // / green looking like one family, the way the illustration's blue + green +
  // grey do.
  Color rotated(double degrees, double chromaScale) => hsl
      .withHue((hsl.hue + degrees) % 360)
      .withSaturation((hsl.saturation * chromaScale).clamp(0.0, 1.0))
      .withLightness(lightness)
      .toColor();
  return [accent, rotated(50, 1.0), rotated(300, 0.9)];
}

/// Layout for one alias group's routing graph.
///
/// Nodes stack right-aligned with a fixed pitch and the column is vertically
/// centered; the pill's vertical centre is the middle of that column, which is
/// what makes a single-option group read as a straight line. When the content
/// does not fit the viewport the canvas grows instead of compressing, and the
/// caller scrolls it.
AliasRoutingGeometry computeAliasRoutingGeometry({
  required Size available,
  required int optionCount,
  required AliasRouteMode mode,
  required int? activeIndex,
  required List<Color> palette,
  required TextScaler textScaler,
  Color? mutedColor,
  Color? failColor,
}) {
  // Text scale stretches the node so a large system font does not overflow the
  // dense card's rows. Capped: past 1.4x the graph would be all whitespace.
  final scale = textScaler.scale(1.0).clamp(1.0, 1.4).toDouble();
  final nodeH = kAliasNodeHeight * scale;
  final pillH = kAliasPillHeight * scale;
  final count = math.max(optionCount, 0);

  // Width: shrink the pill, then the node, down to their floors. Below those
  // floors the canvas is allowed to outgrow the viewport and scroll, rather
  // than crushing the labels into ellipses.
  var pillW = kAliasPillWidth;
  var nodeW = kAliasNodeWidth;
  final floorWidth =
      kAliasGraphPad * 2 +
      kAliasMinPillWidth +
      kAliasPillToNode +
      kAliasMinNodeWidth;
  final canvasW = math
      .max(available.width.isFinite ? available.width : floorWidth, floorWidth)
      .toDouble();
  final innerW = canvasW - kAliasGraphPad * 2;
  var over = pillW + kAliasPillToNode + nodeW - innerW;
  if (over > 0) pillW = math.max(kAliasMinPillWidth, pillW - over);
  over = pillW + kAliasPillToNode + nodeW - innerW;
  if (over > 0) nodeW = math.max(kAliasMinNodeWidth, nodeW - over);

  // Height: the node column, centered when there is room to spare.
  final gaps = math.max(count - 1, 0);
  final column = count * nodeH + gaps * kAliasNodeGap;
  final canvasH = math.max(
    available.height.isFinite ? available.height : 0.0,
    kAliasGraphPad * 2 + pillH + column + kAliasGraphBottomInset,
  );
  final usableH = canvasH - kAliasGraphPad - kAliasGraphBottomInset;
  final columnTop = kAliasGraphPad + math.max(0.0, (usableH - column) / 2);

  final nodeLeft = canvasW - kAliasGraphPad - nodeW;
  final nodes = <Rect>[
    for (var i = 0; i < count; i++)
      Rect.fromLTWH(
        nodeLeft,
        columnTop + i * (nodeH + kAliasNodeGap),
        nodeW,
        nodeH,
      ),
  ];
  final pill = Rect.fromLTWH(
    kAliasGraphPad,
    columnTop + column / 2 - pillH / 2,
    pillW,
    pillH,
  );

  final accent = palette.isEmpty ? const Color(0xFF1B7DA7) : palette.first;
  final muted = mutedColor ?? accent;
  final error = failColor ?? const Color(0xFFD9534F);
  final edges = <AliasRoutingEdge>[];
  final failLinks = <AliasFailLink>[];

  Offset anchorIn(Rect node) => Offset(node.left, node.center.dy);

  switch (mode) {
    case AliasRouteMode.defaultMode:
      // One chosen card, every other route present but not taken — the SVG's
      // first panel: a solid accent edge plus dashed grey alternatives.
      for (var i = 0; i < nodes.length; i++) {
        final taken = i == activeIndex;
        edges.add(
          AliasRoutingEdge(
            start: pill.centerRight,
            end: anchorIn(nodes[i]),
            optionIndex: i,
            kind: taken ? AliasEdgeKind.taken : AliasEdgeKind.candidate,
            color: taken ? accent : muted,
            arrow: taken,
            dashed: !taken,
          ),
        );
      }
    case AliasRouteMode.loadBalance:
      // Every option takes traffic. The SVG colors the three routes to show
      // they are peers; the caption explains that weight is not shown.
      for (var i = 0; i < nodes.length; i++) {
        edges.add(
          AliasRoutingEdge(
            start: pill.centerRight,
            end: anchorIn(nodes[i]),
            optionIndex: i,
            kind: AliasEdgeKind.taken,
            color: palette[i % palette.length],
          ),
        );
      }
    case AliasRouteMode.fallback:
      // The SVG draws a single path leaving the pill: requests always enter at
      // the first option. Failures then walk down the column.
      if (nodes.isNotEmpty) {
        edges.add(
          AliasRoutingEdge(
            start: pill.centerRight,
            end: anchorIn(nodes.first),
            optionIndex: 0,
            kind: AliasEdgeKind.taken,
            color: accent,
          ),
        );
      }
      for (var i = 0; i + 1 < nodes.length; i++) {
        failLinks.add(
          AliasFailLink(
            Offset(nodes[i].center.dx, nodes[i].bottom + 1),
            Offset(nodes[i + 1].center.dx, nodes[i + 1].top - 1),
          ),
        );
      }
  }

  // Reference [error] so the palette/fail colors stay one code path even when
  // this mode draws no fail links.
  assert(error != Colors.transparent || failLinks.isEmpty);

  return AliasRoutingGeometry(
    canvas: Size(canvasW, canvasH),
    pill: pill,
    nodes: nodes,
    edges: edges,
    failLinks: failLinks,
    namesTop: pill.bottom + 8 * scale,
    namesWidth: math.max(pillW, nodeLeft - kAliasGraphPad * 2 - pillW),
    nodeHeight: nodeH,
    scale: scale,
  );
}

/// Draws the graph's edges behind the node widgets.
///
/// Nodes are widgets, so this painter knows nothing about their contents — it
/// works entirely off [AliasRoutingGeometry], which is also what placed them.
class AliasRoutingPainter extends CustomPainter {
  final AliasRoutingGeometry geometry;
  final Color failColor;

  const AliasRoutingPainter({required this.geometry, required this.failColor});

  /// Cheap change token: two equal signatures mean nothing visible moved.
  String get signature {
    final buffer = StringBuffer()
      ..write(geometry.canvas.width)
      ..write('x')
      ..write(geometry.canvas.height);
    for (final edge in geometry.edges) {
      buffer
        ..write('|')
        ..write(edge.optionIndex)
        ..write(edge.kind.index)
        ..write(edge.color.toARGB32())
        ..write(edge.dashed ? 'd' : 's')
        ..write(edge.arrow ? 'a' : 'n')
        ..write(edge.start.dx.round())
        ..write(',')
        ..write(edge.start.dy.round())
        ..write('>')
        ..write(edge.end.dy.round());
    }
    for (final link in geometry.failLinks) {
      buffer
        ..write('|f')
        ..write(link.start.dy.round())
        ..write('>')
        ..write(link.end.dy.round());
    }
    return buffer.toString();
  }

  @override
  void paint(Canvas canvas, Size size) {
    for (final edge in geometry.edges) {
      _paintEdge(
        canvas,
        start: edge.start,
        end: edge.end,
        color: edge.color,
        dashed: edge.dashed,
        arrow: edge.arrow,
        strokeWidth: edge.kind == AliasEdgeKind.taken ? 1.8 : 1.4,
      );
    }
    for (final link in geometry.failLinks) {
      _paintFailLink(canvas, link);
    }
  }

  /// A pill → node hop: a horizontal-tangent cubic, so edges leave and arrive
  /// flat and a fan of them reads as a bundle rather than a bundle of splines.
  void _paintEdge(
    Canvas canvas, {
    required Offset start,
    required Offset end,
    required Color color,
    required bool dashed,
    required bool arrow,
    required double strokeWidth,
  }) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = strokeWidth
      ..strokeCap = StrokeCap.round;

    // Stop short of the node so the arrow head is not buried under the card.
    final tip = arrow ? Offset(end.dx - kAliasArrowLength, end.dy) : end;
    final path = Path()
      ..moveTo(start.dx, start.dy)
      ..cubicTo(
        start.dx + (tip.dx - start.dx) * 0.45,
        start.dy,
        tip.dx - (tip.dx - start.dx) * 0.45,
        tip.dy,
        tip.dx,
        tip.dy,
      );

    if (dashed) {
      _paintDashed(canvas, path, paint, dash: 3, gap: 4);
    } else {
      canvas.drawPath(path, paint);
    }
    if (arrow) {
      _paintArrowHead(
        canvas,
        tip: end,
        color: color,
        direction: Axis.horizontal,
      );
    }
  }

  /// A `fallback` hand-over: a short dashed red drop with a downward arrow,
  /// matching the SVG's "failed → try next" transition.
  void _paintFailLink(Canvas canvas, AliasFailLink link) {
    final paint = Paint()
      ..color = failColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round;
    final tip = Offset(link.end.dx, link.end.dy - kAliasArrowLength);
    final path = Path()
      ..moveTo(link.start.dx, link.start.dy)
      ..lineTo(tip.dx, tip.dy);
    _paintDashed(canvas, path, paint, dash: 4, gap: 3);
    _paintArrowHead(
      canvas,
      tip: link.end,
      color: failColor,
      direction: Axis.vertical,
    );
  }

  void _paintDashed(
    Canvas canvas,
    Path path,
    Paint paint, {
    required double dash,
    required double gap,
  }) {
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final next = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), paint);
        distance = next + gap;
      }
    }
  }

  void _paintArrowHead(
    Canvas canvas, {
    required Offset tip,
    required Color color,
    required Axis direction,
  }) {
    const halfWidth = 4.0;
    final path = Path();
    if (direction == Axis.horizontal) {
      path
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - kAliasArrowLength, tip.dy - halfWidth)
        ..lineTo(tip.dx - kAliasArrowLength, tip.dy + halfWidth);
    } else {
      path
        ..moveTo(tip.dx, tip.dy)
        ..lineTo(tip.dx - halfWidth, tip.dy - kAliasArrowLength)
        ..lineTo(tip.dx + halfWidth, tip.dy - kAliasArrowLength);
    }
    canvas.drawPath(path..close(), Paint()..color = color);
  }

  @override
  bool shouldRepaint(AliasRoutingPainter oldDelegate) =>
      oldDelegate.signature != signature || oldDelegate.failColor != failColor;
}

// ---------------------------------------------------------------------------
// Widget
// ---------------------------------------------------------------------------

/// One alias group drawn as a routing diagram: the group's input model on the
/// left, one option card per route on the right, and an edge per route whose
/// styling follows the group's [AliasRouteMode].
///
/// Nodes are real widgets ([AliasOptionCard]) so they keep the card view's
/// icons, masking and tap-to-activate behaviour; only the edges are painted.
///
/// Deliberately absent from the diagram, because the model does not carry the
/// data: per-option weights (`w=5` in the illustration) and per-option runtime
/// status (`200 ✓` / `429 ✕`). Painting invented figures next to real routing
/// would misdescribe how requests are handled.
class AliasRoutingGraph extends StatelessWidget {
  final AliasGroup group;
  final bool saving;
  final ValueChanged<Alias> onActivate;
  final void Function(int index, int offset) onMove;

  const AliasRoutingGraph({
    super.key,
    required this.group,
    required this.onActivate,
    required this.onMove,
    this.saving = false,
  });

  /// Index of the option that currently takes traffic, or null when a
  /// default-mode group has nothing activated yet.
  int? get _activeIndex {
    if (!group.supportsActivation) return null;
    if (group.activeId != null) {
      final byId = group.options.indexWhere((a) => a.id == group.activeId);
      if (byId >= 0) return byId;
    }
    final byFlag = group.options.indexWhere((a) => a.isActive);
    return byFlag >= 0 ? byFlag : null;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final l10n = context.l10n;

    if (group.options.isEmpty) {
      return Center(
        child: Text(
          l10n.aliasGraphNoOptions,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurface.withValues(alpha: 0.6),
          ),
        ),
      );
    }

    final palette = aliasEdgePalette(context.accent, colors.brightness);
    final muted = colors.onSurfaceVariant.withValues(alpha: 0.5);
    final isRegexGroup = group.options.any((o) => o.isRegex);

    return LayoutBuilder(
      builder: (context, constraints) {
        final geometry = computeAliasRoutingGeometry(
          available: constraints.biggest,
          optionCount: group.options.length,
          mode: group.routeMode,
          activeIndex: _activeIndex,
          palette: palette,
          mutedColor: muted,
          failColor: colors.error,
          textScaler: MediaQuery.textScalerOf(context),
        );

        final canvas = SizedBox(
          width: geometry.canvas.width,
          height: geometry.canvas.height,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              // Edges first, behind everything else.
              Positioned.fill(
                child: CustomPaint(
                  key: const ValueKey('alias-routing-edges'),
                  painter: AliasRoutingPainter(
                    geometry: geometry,
                    failColor: colors.error,
                  ),
                ),
              ),
              // Stage caption above the pill.
              Positioned(
                left: geometry.pill.left,
                top: math.max(0.0, geometry.pill.top - 18 * geometry.scale),
                width: geometry.pill.width,
                child: Text(
                  l10n.aliasGraphPillLabel,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurface.withValues(alpha: 0.55),
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              Positioned.fromRect(
                rect: geometry.pill,
                child: _AliasPill(
                  label: group.inputModelId,
                  isRegex: isRegexGroup,
                ),
              ),
              if (group.announcedNames.isNotEmpty)
                Positioned(
                  left: geometry.pill.left,
                  top: geometry.namesTop,
                  width: geometry.namesWidth,
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final name in group.announcedNames)
                        AliasNameChip(name: name),
                    ],
                  ),
                ),
              for (var i = 0; i < group.options.length; i++)
                Positioned.fromRect(
                  rect: geometry.nodes[i],
                  child: AliasOptionCard(
                    key: ValueKey(group.options[i].id),
                    alias: group.options[i],
                    supportsActivation: group.supportsActivation && !saving,
                    dense: true,
                    footer: _footer(
                      context,
                      group.options[i],
                      i,
                      active: i == _activeIndex,
                    ),
                  ),
                ),
              for (var i = 0; i < geometry.failLinks.length; i++)
                Positioned(
                  left: geometry.failLinks[i].start.dx + 8,
                  top: geometry.failLinks[i].start.dy,
                  width: geometry.nodes[i].width - 16,
                  child: Text(
                    l10n.aliasGraphFailedToNext,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 9,
                      color: colors.error,
                    ),
                  ),
                ),
            ],
          ),
        );

        Widget scrollable(Widget child) => SingleChildScrollView(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: child,
          ),
        );

        // Only scroll horizontally when the canvas genuinely cannot fit;
        // otherwise the outer vertical scroll view carries the overflow.
        return scrollable(canvas);
      },
    );
  }

  /// The row under an option card: the activate dot for a default-mode group,
  /// or the priority arrows for load-balance / fallback.
  Widget _footer(
    BuildContext context,
    Alias alias,
    int index, {
    required bool active,
  }) {
    if (!group.supportsActivation) {
      return AliasPriorityControls(
        alias: alias,
        index: index,
        count: group.options.length,
        enabled: !saving,
        dense: true,
        onMove: (offset) => onMove(index, offset),
      );
    }
    return AliasActivationDot(
      active: active,
      enabled: !saving,
      onTap: saving ? null : () => onActivate(alias),
    );
  }
}

/// The alias itself: a horizontal pill naming the input model that clients
/// ask for. Styled after the SVG's pill (rounded to half its height, accent
/// tint fill, accent border).
class _AliasPill extends StatelessWidget {
  final String label;
  final bool isRegex;

  const _AliasPill({required this.label, required this.isRegex});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: context.accentSurface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: context.accent.withValues(alpha: 0.4),
          width: 1.4,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (isRegex) ...[
              Icon(
                Icons.data_object,
                size: 12,
                color: context.onAccentSurface.withValues(alpha: 0.75),
              ),
              const SizedBox(width: 4),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: monoFontFamily,
                  fontFamilyFallback: kMonoFontFamilyFallback,
                  fontWeight: FontWeight.w700,
                  color: context.onAccentSurface,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// The radio dot that marks (and sets) the chosen option in a default-mode
/// group — the SVG's filled/hollow circle beside each provider card.
class AliasActivationDot extends StatelessWidget {
  final bool active;
  final bool enabled;
  final VoidCallback? onTap;

  const AliasActivationDot({
    super.key,
    required this.active,
    this.enabled = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final color = active
        ? context.onAccentSurface
        : colors.onSurface.withValues(alpha: enabled ? 0.4 : 0.2);
    return Align(
      alignment: Alignment.centerRight,
      child: Tooltip(
        message: active
            ? l10n.aliasCardSelected
            : (enabled
                  ? l10n.aliasCardTapToSelect
                  : l10n.aliasCardTargetUnavailable),
        child: InkWell(
          borderRadius: BorderRadius.circular(999),
          onTap: enabled ? onTap : null,
          child: Padding(
            padding: const EdgeInsets.all(4),
            child: Container(
              width: 16,
              height: 16,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: color, width: 1.6),
              ),
              child: active
                  ? Center(
                      child: Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: color,
                        ),
                      ),
                    )
                  : null,
            ),
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Test hooks
// ---------------------------------------------------------------------------

/// Layout used by the widget tests. Exposes the pure function without a
/// `pumpWidget`, so geometry assertions stay fast and readable.
@visibleForTesting
AliasRoutingGeometry debugAliasRoutingGeometry({
  double width = 800,
  double height = 600,
  required int optionCount,
  AliasRouteMode mode = AliasRouteMode.defaultMode,
  int? activeIndex,
}) => computeAliasRoutingGeometry(
  available: Size(width, height),
  optionCount: optionCount,
  mode: mode,
  activeIndex: activeIndex,
  palette: const [Color(0xFF1B7DA7), Color(0xFF3F8B5F), Color(0xFF7A4FA7)],
  textScaler: TextScaler.noScaling,
);
