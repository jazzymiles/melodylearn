import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private static let supportedDropExtensions: Set<String> = [
    "mxl", "musicxml", "xml", "mid", "midi", "sf2",
  ]

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)
    // Keep the score, transport and piano reachable at the smallest window size.
    self.contentMinSize = NSSize(width: 800, height: 600)
    self.registerForDraggedTypes([.fileURL])

    MIDIOutput.register(with: flutterViewController.registrar(forPlugin: "MelodyLearnMIDIOutput"))
    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()
  }

  private func extractSupportedFileURL(from sender: NSDraggingInfo) -> URL? {
    guard let urls = sender.draggingPasteboard.readObjects(
      forClasses: [NSURL.self],
      options: [.urlReadingFileURLsOnly: true]
    ) as? [URL] else {
      return nil
    }
    return urls.first {
      Self.supportedDropExtensions.contains($0.pathExtension.lowercased())
    }
  }

  func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
    return extractSupportedFileURL(from: sender) != nil ? .copy : []
  }

  func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
    guard let url = extractSupportedFileURL(from: sender),
          let controller = contentViewController as? FlutterViewController else {
      return false
    }
    let channel = FlutterMethodChannel(
      name: "melodylearn/menu",
      binaryMessenger: controller.engine.binaryMessenger
    )
    channel.invokeMethod("openFile", arguments: url.path)
    return true
  }
}
