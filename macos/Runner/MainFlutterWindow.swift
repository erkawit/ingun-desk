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
    if isSetup { becomeInstaller(NSSize(width: 920, height: 580)) }

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  /// The same rule as isSetupCopy in lib/setup/install.dart: started from the
  /// disk image, or from where macOS runs downloaded apps that never moved.
  private var isSetup: Bool {
    let path = Bundle.main.bundlePath
    return CommandLine.arguments.contains("--setup") || path.hasPrefix("/Volumes/IngUn Desk") || path.contains("/AppTranslocation/")
  }

  /// The installer's look: fixed size, with the content under the title bar.
  /// Later than this, such a change would take the keyboard from the content.
  private func becomeInstaller(_ size: NSSize) {
    styleMask = [.titled, .closable, .miniaturizable, .fullSizeContentView]
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    isRestorable = false
    for b in [NSWindow.ButtonType.closeButton, .miniaturizeButton, .zoomButton] { standardWindowButton(b)?.isHidden = true }
    setContentSize(size)
    center()
  }
}
