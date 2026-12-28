import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  // The app stays reachable without its window; lib/desktop.dart decides.
  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return false
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }

  override func applicationDidFinishLaunching(_ notification: Notification) {
    // Not passed to super: FlutterAppDelegate has no such method, and calling it
    // breaks off the launch before the window gets the keyboard.
    // Opened by macOS at login: only the icon in the menu bar shows.
    let event = NSAppleEventManager.shared().currentAppleEvent
    if event?.eventID == kAEOpenApplication,
      event?.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == keyAELaunchedAsLogInItem
    {
      mainFlutterWindow?.orderOut(nil)
    } else {
      takeKeys()
    }
  }

  override func applicationDidBecomeActive(_ notification: Notification) {
    takeKeys()
  }

  /// macOS can show the window without giving it the keyboard.
  private func takeKeys() {
    guard NSApp.keyWindow == nil, let window = mainFlutterWindow, window.isVisible, !window.isMiniaturized else { return }
    window.makeKeyAndOrderFront(nil)
  }

  /// A click on the Dock icon brings the window back.
  override func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
    if !hasVisibleWindows { mainFlutterWindow?.makeKeyAndOrderFront(nil) }
    return true
  }
}
