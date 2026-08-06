import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  /// When the user clicks the dock icon and no windows are currently
  /// visible (silent launch keeps MainFlutterWindow hidden via orderOut
  /// at startup), bring any hidden but recoverable window back to the
  /// front. Without this override, clicking the dock icon with a hidden
  /// window does nothing -- the user would have to find the tray icon or
  /// quit and relaunch the app to recover the window.
  override func applicationShouldHandleReopen(
    _ sender: NSApplication,
    hasVisibleWindows flag: Bool
  ) -> Bool {
    if !flag {
      for window in sender.windows where window.canBecomeKey {
        window.makeKeyAndOrderFront(nil)
        break
      }
    }
    return true
  }
}
