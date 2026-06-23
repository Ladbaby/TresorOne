import 'package:flutter/material.dart';

/// HTTP status code badge with color coding (2xx=green, 4xx=amber, 5xx=red).
class HttpStatusBadge extends StatelessWidget {
  final int status;

  const HttpStatusBadge({required this.status, super.key});

  @override
  Widget build(BuildContext context) {
    final color = status >= 500
        ? Colors.red
        : status >= 400
        ? Colors.amber
        : Colors.green;

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        '$status',
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
