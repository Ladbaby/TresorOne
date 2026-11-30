import 'dart:ui';

import 'package:flutter/material.dart';

import '../l10n/app_localizations.dart';

/// Error snackbar with an optional retry action button.
///
/// When [onRetry] is provided, a localized "Retry" button appears next to
/// the error message. This allows users to re-attempt a failed operation
/// without navigating away.
///
/// A SnackBar builds its content in the constructor, where no BuildContext
/// exists. Callers that have one should pass `retryLabel: context.l10n
/// .actionRetry`; otherwise the label falls back to a lookup against the
/// platform locale (system-language aware, not the in-app override).
class ErrorSnackbar extends SnackBar {
  ErrorSnackbar({
    super.key,
    required String message,
    Color? backgroundColor,
    Duration? duration,
    VoidCallback? onRetry,
    String? retryLabel,
  }) : super(
         content: Row(
           children: [
             Icon(Icons.error_outline, color: Colors.white, size: 20),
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
                 label: retryLabel ?? _fallbackRetryLabel(),
                 textColor: Colors.white,
                 onPressed: onRetry,
               )
             : null,
       );

  /// Resolves "Retry" without a BuildContext; falls back to English for
  /// unsupported locales so the lookup never throws.
  static String _fallbackRetryLabel() {
    final locale = PlatformDispatcher.instance.locale;
    final l10n = locale.languageCode == 'zh'
        ? lookupAppLocalizations(const Locale('zh'))
        : lookupAppLocalizations(const Locale('en'));
    return l10n.actionRetry;
  }
}
