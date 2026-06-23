import 'package:flutter/material.dart';

/// HTTP method badge with color coding (GET=green, POST=blue, PUT=orange, DELETE=red).
class MethodBadge extends StatelessWidget {
  final String method;

  const MethodBadge({required this.method, super.key});

  Color get _color {
    switch (method.toUpperCase()) {
      case 'GET':
        return Colors.green;
      case 'POST':
        return Colors.blue;
      case 'PUT':
        return Colors.orange;
      case 'DELETE':
        return Colors.red;
      default:
        return Colors.grey;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: _color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        method,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: _color,
          fontWeight: FontWeight.bold,
        ),
      ),
    );
  }
}
