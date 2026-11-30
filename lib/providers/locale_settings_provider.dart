import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// User-selected UI language.
enum AppLanguage {
  /// Use the operating system's language (resolved against
  /// `AppLocalizations.supportedLocales`).
  system(null),
  english(Locale('en')),
  chinese(Locale('zh'));

  const AppLanguage(this.locale);

  /// The concrete locale to force, or `null` to follow the system.
  final Locale? locale;

  /// Value persisted in SharedPreferences / used by the Settings dropdown.
  String get storageKey => name;

  static AppLanguage fromStorage(String? value) {
    for (final language in AppLanguage.values) {
      if (language.storageKey == value) return language;
    }
    return AppLanguage.system;
  }
}

/// Language preference for the app UI.
///
/// Persists the chosen [AppLanguage] in SharedPreferences under
/// [storageKey]. `TresorApp` reads this to force a locale on top of the
/// system locale via `Localizations.override`.
final localeSettingsProvider =
    NotifierProvider<LocaleSettingsNotifier, AppLanguage>(
      LocaleSettingsNotifier.new,
    );

class LocaleSettingsNotifier extends Notifier<AppLanguage> {
  static const String storageKey = 'app_language';

  /// Pre-loaded value used by `main()` to seed the provider before `runApp`,
  /// so the first frame already renders in the saved language.
  final AppLanguage? _initial;

  LocaleSettingsNotifier() : _initial = null;

  LocaleSettingsNotifier.withInitial(this._initial);

  @override
  AppLanguage build() => _initial ?? AppLanguage.system;

  /// Load the persisted preference.
  Future<void> loadPersisted() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      state = AppLanguage.fromStorage(prefs.getString(storageKey));
    } catch (_) {
      // Prefs unavailable (e.g. unit tests) — keep the current value.
    }
  }

  /// Persist and apply [language].
  Future<void> set(AppLanguage language) async {
    state = language;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(storageKey, language.storageKey);
    } catch (_) {
      // Nothing to roll back: the in-memory choice still applies.
    }
  }
}

/// Read the persisted language without going through the provider, for use
/// in `main()` before `runApp`.
Future<AppLanguage> loadInitialAppLanguage() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return AppLanguage.fromStorage(
      prefs.getString(LocaleSettingsNotifier.storageKey),
    );
  } catch (_) {
    return AppLanguage.system;
  }
}
