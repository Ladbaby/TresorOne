import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../l10n/l10n.dart';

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
            // 'disconnected' stays lowercase: a widget test asserts it and it
            // reads as a status token rather than sentence copy.
            host ?? context.l10n.widgetDisconnected,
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
      message: context.l10n.widgetConnectToRemote,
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
