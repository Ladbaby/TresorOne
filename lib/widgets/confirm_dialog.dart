import 'package:flutter/material.dart';

import '../l10n/l10n.dart';

/// Confirmation dialog for destructive actions.
///
/// [confirmText] and [cancelText] default to the localized Delete / Cancel
/// strings; callers should pass already-localized text when overriding.
Future<bool> showConfirmDialog({
  required BuildContext context,
  required String title,
  required String message,
  String? confirmText,
  String? cancelText,
  bool destructive = true,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(false),
          child: Text(cancelText ?? context.l10n.actionCancel),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: destructive ? Colors.red : null,
          ),
          onPressed: () => Navigator.of(context).pop(true),
          child: Text(confirmText ?? context.l10n.actionDelete),
        ),
      ],
    ),
  );
  return result ?? false;
}
