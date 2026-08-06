import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    // Start hidden when silent launch is enabled -- Dart's
    // `AppInitializer` decides visibility after the first frame:
    //   - silent-launch off → `applyWindowState(hide: false)` calls
    //     show()/focus() and the window appears (~1 frame after launch).
    //   - silent-launch on  → window stays hidden, only the tray icon
    //     is visible; the user restores it from the tray.
    //
    // The runner unconditionally hides here so we never start with a
    // visible window the user didn't ask for. This is the macOS
    // counterpart to the first-frame show-gate on Windows/Linux.
    //
    // AppDelegate.applicationShouldHandleReopen recovers a hidden
    // window when the user clicks the dock icon.
    self.orderOut(nil)
  }
}
