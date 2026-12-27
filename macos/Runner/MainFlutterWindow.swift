import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(NSRect(origin: windowFrame.origin, size: NSSize(width: 1080, height: 720)), display: true)
    self.center()
    // Closed windows come back from the Dock and the menu bar.
    self.isReleasedWhenClosed = false

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  /// AppKit takes the keyboard from the content when the frame changes, as it
  /// does for the installer's window.
  override var styleMask: NSWindow.StyleMask {
    didSet {
      if let c = contentViewController, firstResponder === self { makeFirstResponder(c) }
    }
  }
}
