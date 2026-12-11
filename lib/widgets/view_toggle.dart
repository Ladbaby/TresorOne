import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Icon-only [SegmentedButton] used by section headers to swap a section
/// between two renderings (bar chart / heatmap, leaderboard / table, routing
/// graph / cards).
///
/// Shared so every section gets the same compact, accent-tinted styling
/// instead of duplicating the [ButtonStyle] block.
class ViewToggle<T> extends StatelessWidget {
  final T selected;
  final void Function(T value) onSelected;
  final List<ButtonSegment<T>> segments;

  const ViewToggle({
    super.key,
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
