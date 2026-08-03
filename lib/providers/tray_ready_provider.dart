import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Whether the system tray icon has finished initializing.
///
/// `SystemTrayWidget._initTray()` runs in `initState()` and is
/// fire-and-forget, so callers that need to interact with the tray
/// (notably the silent-launch toggle and the startup silent-launch
/// path in `main.dart`) must wait for this flag to flip to `true`
/// before hiding the window.
///
/// On platforms without a tray (mobile, web) this stays `false`
/// permanently; the silent-launch UI itself is hidden behind
/// `Platform.isWindows || Platform.isLinux || Platform.isMacOS`.
final trayReadyProvider = StateProvider<bool>((ref) => false);
