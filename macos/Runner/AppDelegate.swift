import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private static let supportedExtensions: Set<String> = [
    "mxl", "musicxml", "xml", "sf2",
  ]
  private var pendingOpenFilePath: String?

  override func applicationDidFinishLaunching(_ notification: Notification) {
    // Flutter forwards this lifecycle notification to plugins separately, and
    // some Flutter versions do not implement this optional superclass method.
    if FlutterAppDelegate.instancesRespond(
      to: #selector(NSApplicationDelegate.applicationDidFinishLaunching(_:))
    ) {
      super.applicationDidFinishLaunching(notification)
    }

    // Set the running application's Dock icon from this bundle, even when
    // Launch Services still has a placeholder cached for an earlier build.
    if let iconURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
       let icon = NSImage(contentsOf: iconURL) {
      NSApp.applicationIconImage = icon
    }

    if let pending = pendingOpenFilePath {
      pendingOpenFilePath = nil
      DispatchQueue.main.async { [weak self] in
        self?.sendOpenFileToFlutter(pending)
      }
    }
  }

  private func sendOpenFileToFlutter(_ path: String) {
    guard let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      pendingOpenFilePath = path
      return
    }
    let channel = FlutterMethodChannel(
      name: "melodylearn/menu",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.invokeMethod("openFile", arguments: path)
  }

  override func application(_ sender: NSApplication, openFiles filenames: [String]) {
    if let match = filenames.first(where: {
      Self.supportedExtensions.contains(URL(fileURLWithPath: $0).pathExtension.lowercased())
    }) {
      sendOpenFileToFlutter(match)
      sender.reply(toOpenOrPrint: .success)
    } else {
      sender.reply(toOpenOrPrint: .failure)
    }
  }

  @IBAction func openSettings(_ sender: Any?) {
    guard let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "melodylearn/menu",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.invokeMethod("openSettings", arguments: nil)
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
