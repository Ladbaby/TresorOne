import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Connection indicator widget showing green/red dot + server address.
class ConnectionIndicator extends StatelessWidget {
  final String? host;
  final bool isConnected;
  final VoidCallback? onTap;

  const ConnectionIndicator({
    super.key,
    required this.host,
    required this.isConnected,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final indicator = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(
            color: isConnected ? Colors.green : Colors.red,
            shape: BoxShape.circle,
          ),
        ),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            host ?? 'disconnected',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: isConnected ? context.accent : Colors.red,
            ),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
    if (onTap == null) return indicator;
    return Tooltip(
      message: 'Connect to Remote',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: indicator,
          ),
        ),
      ),
    );
  }
}
