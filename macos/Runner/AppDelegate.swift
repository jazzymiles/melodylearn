import Cocoa
import FlutterMacOS

@main
class AppDelegate: FlutterAppDelegate {
  private static let supportedExtensions: Set<String> = [
    "mxl", "musicxml", "xml", "mid", "midi", "sf2",
  ]
  private var pendingOpenFilePath: String?
  private var menuChannel: FlutterMethodChannel?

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

    configureMenuChannelIfNeeded()
    if let pending = pendingOpenFilePath {
      DispatchQueue.main.async { [weak self] in
        self?.sendOpenFileToFlutter(pending)
      }
    }
  }

  private func configureMenuChannelIfNeeded() {
    guard menuChannel == nil,
          let controller = mainFlutterWindow?.contentViewController as? FlutterViewController else {
      return
    }
    let channel = FlutterMethodChannel(
      name: "melodylearn/menu",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.setMethodCallHandler { [weak self] call, result in
      if call.method == "consumePendingOpenFile" {
        let pending = self?.pendingOpenFilePath
        self?.pendingOpenFilePath = nil
        result(pending)
      } else {
        result(FlutterMethodNotImplemented)
      }
    }
    menuChannel = channel
  }

  private func sendOpenFileToFlutter(_ path: String) {
    pendingOpenFilePath = path
    configureMenuChannelIfNeeded()
    guard let channel = menuChannel else {
      return
    }
    channel.invokeMethod("openFile", arguments: path) { [weak self] response in
      if response is FlutterError || (response as? NSObject) == FlutterMethodNotImplemented {
        return
      }
      if self?.pendingOpenFilePath == path {
        self?.pendingOpenFilePath = nil
      }
    }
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

  @IBAction func openAbout(_ sender: Any?) {
    let credits = NSMutableAttributedString()
    if let notices = Bundle.main.url(forResource: "ThirdPartyNotices", withExtension: "txt") {
      let title = Bundle.main.localizedString(
        forKey: "ThirdPartyNotices", value: "Credits and licenses", table: "MainMenu"
      )
      credits.append(NSAttributedString(string: title, attributes: [.link: notices]))
    }
    credits.append(NSAttributedString(string: """


      Erik Satie · Mutopia Project
      Gymnopédie No. 1 — Evin Robertson
      Gnossienne No. 1 — Knute Snortum

      Ludwig van Beethoven
      Für Elise — Ed Muirhead (Dundee Piano)

      FluidR3 GM — Frank Wen
      Bravura, Petaluma — Steinberg
      Material Icons — Google
      """))
    let alignment = NSMutableParagraphStyle()
    alignment.alignment = .center
    credits.addAttributes(
      [.font: NSFont.systemFont(ofSize: NSFont.smallSystemFontSize), .paragraphStyle: alignment],
      range: NSRange(location: 0, length: credits.length)
    )
    NSApp.orderFrontStandardAboutPanel(options: [.credits: credits])
  }

  override func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
    return true
  }

  override func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool {
    return true
  }
}
