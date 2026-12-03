import 'dart:io' show Platform;

/// True when running on a desktop OS (Windows, macOS, Linux).
///
/// This is a *capability* check, not a size check: it gates everything that
/// depends on a real OS window or on a desktop-only plugin —
///
/// - `window_manager` / `tray_manager` (no iOS or Android implementation),
/// - `launch_at_startup`,
/// - the frameless custom title bar and drag-to-resize overlay,
/// - native local-mode daemon execution ([LocalModeService]).
///
/// Note that a wide viewport is NOT the same thing: an iPad in landscape
/// renders the desktop layout but must never mount the custom title bar, or
/// users get minimize/maximize/close buttons that call into a plugin which
/// does not exist on iOS.
bool get isDesktopOS =>
    Platform.isWindows || Platform.isLinux || Platform.isMacOS;

/// True when running on a mobile OS (iOS, Android).
///
/// Both platforms share the same UI contract: OS-provided status bar and
/// home-indicator insets, no custom window chrome, and remote mode only.
bool get isMobileOS => Platform.isIOS || Platform.isAndroid;
