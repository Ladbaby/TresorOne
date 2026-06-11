import 'package:flutter/material.dart';

/// Error snackbar with an optional retry action button.
///
/// When [onRetry] is provided, a "Retry" button appears next to the error
/// message. This allows users to re-attempt a failed operation without
/// navigating away.
class ErrorSnackbar extends SnackBar {
  ErrorSnackbar({
    super.key,
    required String message,
    Color? backgroundColor,
    Duration? duration,
    VoidCallback? onRetry,
  }) : super(
          content: Row(
            children: [
              Icon(
                Icons.error_outline,
                color: Colors.white,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  message,
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ],
          ),
          backgroundColor: backgroundColor ?? Colors.red,
          duration: duration ?? const Duration(seconds: 4),
          action: onRetry != null
              ? SnackBarAction(
                  label: 'Retry',
                  textColor: Colors.white,
                  onPressed: onRetry,
                )
              : null,
        );
}
