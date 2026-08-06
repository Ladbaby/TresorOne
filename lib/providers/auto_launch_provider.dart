import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:launch_at_startup/launch_at_startup.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Provider that tracks the user's auto-launch preference.
///
/// Persisted in SharedPreferences under [_prefsKey]. Default is `false`.
/// On desktop platforms, toggling this setting registers or unregisters
/// the app for OS-level auto-start (Windows scheduled task, macOS LaunchAtLogin,
/// Linux .desktop autostart file).
///
/// On startup [loadPersisted] is called from `main.dart`. The OS-level
/// registration is synced immediately when the user toggles the setting.
final autoLaunchProvider = NotifierProvider<AutoLaunchNotifier, bool>(
  AutoLaunchNotifier.new,
);

class AutoLaunchNotifier extends Notifier<bool> {
  static const String _prefsKey = 'auto_launch_enabled';

  @override
  bool build() => false;

  /// Load persisted preference from SharedPreferences.
  ///
  /// Called once at startup from `main.dart`. After loading, syncs the
  /// OS-level auto-start registration to match the persisted value.
  Future<void> loadPersisted() async {
    final prefs = await SharedPreferences.getInstance();
    final value = prefs.getBool(_prefsKey) ?? false;
    state = value;

    // Sync OS-level registration on startup (skip in debug to avoid
    // polluting autostart during development)
    if (!kDebugMode &&
        (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      await _syncOsRegistration(value);
    }
  }

  /// Update the preference, persist it, and sync OS-level registration.
  Future<void> setEnabled(bool value) async {
    state = value;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_prefsKey, value);

    // Only affect desktop platforms
    if (Platform.isWindows || Platform.isLinux || Platform.isMacOS) {
      // Skip OS-level changes in debug builds
      if (!kDebugMode) {
        await _syncOsRegistration(value);
      }
    }
  }

  /// Sync the OS-level auto-start registration to match [enabled].
  Future<void> _syncOsRegistration(bool enabled) async {
    launchAtStartup.setup(
      appName: 'TresorOne',
      appPath: Platform.resolvedExecutable,
    );

    final currentEnabled = await launchAtStartup.isEnabled();
    if (currentEnabled == enabled) return;

    if (enabled) {
      await launchAtStartup.enable();
    } else {
      await launchAtStartup.disable();
    }
  }
}
