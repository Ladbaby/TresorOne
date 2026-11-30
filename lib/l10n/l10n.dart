import 'package:flutter/widgets.dart';

import 'app_localizations.dart';

/// Convenience accessor for the generated [AppLocalizations].
///
/// Usage: `Text(context.l10n.navDashboard)`.
extension AppLocalizationsX on BuildContext {
  /// Localized strings for the current locale.
  ///
  /// Falls back to English when no [AppLocalizations] delegate is in scope.
  /// Widget tests pump bare `MaterialApp(home: ...)` trees without the l10n
  /// delegates, so a hard `!` (what the generated `of()` does) would throw
  /// there; production always installs the delegates in `TresorApp`.
  AppLocalizations get l10n =>
      Localizations.of<AppLocalizations>(this, AppLocalizations) ??
      _fallbackLocalizations;
}

final AppLocalizations _fallbackLocalizations = lookupAppLocalizations(
  const Locale('en'),
);
