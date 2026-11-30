import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// Compact status indicator for the Rules list. Renders a small colored
/// dot — green when enabled, gray when disabled — **without** any text
/// label. The toggle switch on the same row is the primary indicator of
/// state; the dot exists only so a scrolled-off switch still leaves a
/// visual cue about whether the rule is active.
///
/// Earlier versions rendered a `Chip` with the literal text "Enabled" /
/// "Disabled". On mobile the disabled chip rendered as a hollow gray
/// rectangle that read as a layout bug rather than a status. The current
/// dot-only design avoids the problem while preserving the at-a-glance
/// color signal.
class StatusBadge extends StatelessWidget {
  final bool enabled;

  const StatusBadge({super.key, required this.enabled});

  @override
  Widget build(BuildContext context) {
    final color = enabled ? Colors.green : Colors.grey;
    final l10n = context.l10n;
    return Semantics(
      label: enabled ? l10n.widgetRuleEnabled : l10n.widgetRuleDisabled,
      child: Container(
        width: 10,
        height: 10,
        decoration: BoxDecoration(color: color, shape: BoxShape.circle),
      ),
    );
  }
}
