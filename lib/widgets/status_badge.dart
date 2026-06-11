import 'package:flutter/material.dart';

/// Status badge showing enabled/disabled state.
class StatusBadge extends StatelessWidget {
  final bool enabled;

  const StatusBadge({super.key, required this.enabled});

  @override
  Widget build(BuildContext context) {
    return Chip(
      label: Text(
        enabled ? 'Enabled' : 'Disabled',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: enabled ? Colors.white : Colors.grey,
        ),
      ),
      backgroundColor: enabled ? Colors.green : Colors.grey,
      visualDensity: VisualDensity.compact,
    );
  }
}
