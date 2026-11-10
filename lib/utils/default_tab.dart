import 'package:shared_preferences/shared_preferences.dart';

/// Default landing-tab preference.
///
/// The Settings → Default Tab control writes a tab *label* to
/// [defaultTabKey] in SharedPreferences. This helper resolves that label to a
/// route path so the app can land on the user's chosen tab after connecting.
///
/// The key/labels are shared with `DefaultTabControl` in
/// `lib/screens/settings/settings_pages.dart` — keep them in sync.
const String defaultTabKey = 'default_tab';

/// Label (as stored in prefs) → route path. Order does not matter.
const Map<String, String> defaultTabPaths = <String, String>{
  'Dashboard': '/dashboard',
  'Providers': '/downstreams',
  'Aliases': '/aliases',
  'Rules': '/rules',
  'Logs': '/logs',
  'Settings': '/settings',
};

/// Labels that used to be written to prefs and have since been renamed.
///
/// The Providers tab was called "Downstreams" before the rename, and existing
/// installs still have that string in [defaultTabKey]. Mapping it forward keeps
/// their landing tab working; without this they would silently fall back to
/// [defaultTabPath] — and the Settings dropdown would be handed a value that is
/// no longer one of its items, which asserts.
const Map<String, String> _legacyTabLabels = <String, String>{
  'Downstreams': 'Providers',
};

/// Rewrites a stored label to its current spelling.
String canonicalTabLabel(String label) => _legacyTabLabels[label] ?? label;

/// Path to land on when no (or an unknown) default-tab label is stored.
const String defaultTabPath = '/dashboard';

/// Resolve a stored default-tab [label] to a route path, falling back to
/// [defaultTabPath].
String defaultTabPathForLabel(String? label) {
  if (label == null) return defaultTabPath;
  return defaultTabPaths[canonicalTabLabel(label)] ?? defaultTabPath;
}

/// Synchronous mirror of the stored preference, seeded before `runApp`.
///
/// `GoRouter`'s redirect runs synchronously and cannot await prefs, so the
/// resolved path has to be known up front. Reading it here (rather than
/// hardcoding '/dashboard' in the redirect) is what makes Settings → Default Tab
/// actually decide where the app lands.
String cachedDefaultTabPath = defaultTabPath;

/// Load the preference into [cachedDefaultTabPath] and return it.
Future<String> seedDefaultTabPath() async {
  cachedDefaultTabPath = await resolveDefaultTabPath();
  return cachedDefaultTabPath;
}

/// Read the user's default-tab preference and return the route path to land
/// on. Falls back to [defaultTabPath] when the pref is absent or unknown.
Future<String> resolveDefaultTabPath() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    return defaultTabPathForLabel(prefs.getString(defaultTabKey));
  } catch (_) {
    return defaultTabPath;
  }
}
