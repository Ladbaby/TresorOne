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

/// One folder, spelled the way this OS spells folders.
///
/// Paths reach the UI from several places — `Platform.resolvedExecutable`,
/// `ClientProfileAdapter.joinConfigPath`, a folder the user picked, a symlink
/// target — and they do not agree on separators: a probe joined onto a home
/// path that used a forward slash renders as `home/.agents` on Windows, and a
/// symlink keeps whatever the OS stored (which on Windows can be `/c/Users/...`).
/// A path shown to the user should look like one path, so it is normalised here
/// and nowhere else.
String toNativePath(String path) =>
    path.replaceAll(RegExp(r'[/\\]+'), Platform.pathSeparator);
