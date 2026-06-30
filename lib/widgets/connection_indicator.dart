import 'package:flutter/material.dart';

import '../core/theme.dart';

/// Connection indicator widget showing green/red dot + server address.
class ConnectionIndicator extends StatelessWidget {
  final String? host;
  final bool isConnected;

  const ConnectionIndicator({
    super.key,
    required this.host,
    required this.isConnected,
  });

  @override
  Widget build(BuildContext context) {
    return Row(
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
  }
}
