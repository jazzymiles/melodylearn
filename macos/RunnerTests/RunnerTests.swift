import Cocoa
import FlutterMacOS
import XCTest

class RunnerTests: XCTestCase {

  func testPracticeWindowKeepsControlsReachableWhenResized() throws {
    let window = try XCTUnwrap(NSApplication.shared.windows.first {
      $0.contentViewController is FlutterViewController
    })
    XCTAssertGreaterThanOrEqual(window.contentMinSize.width, 800)
    XCTAssertGreaterThanOrEqual(window.contentMinSize.height, 600)
  }

  func testNativeSettingsMenuItemAndReleaseBundleMetadataAreConfigured() throws {
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String, "MelodyLearn")
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String, "1.0.0")
    let appMenu = try XCTUnwrap(NSApplication.shared.mainMenu?.items.first?.submenu)
    let settingsItem = try XCTUnwrap(appMenu.items.first { $0.keyEquivalent == "," })
    XCTAssertEqual(settingsItem.action, NSSelectorFromString("openSettings:"))
  }

  func testRunningApplicationUsesBundledIcon() throws {
    // This is a hosted test: inspect the actual app after its launch delegate
    // ran. An icon existing in Resources alone does not verify the Dock icon.
    XCTAssertEqual(Bundle.main.bundleURL.pathExtension, "app")
    XCTAssertTrue(NSApplication.shared.isRunning, "The test must run inside the launched application.")
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleIconFile") as? String, "AppIcon")
    XCTAssertEqual(Bundle.main.object(forInfoDictionaryKey: "CFBundleIconName") as? String, "AppIcon")

    let iconURL = try XCTUnwrap(Bundle.main.url(forResource: "AppIcon", withExtension: "icns"))
    let bundledIcon = try XCTUnwrap(NSImage(contentsOf: iconURL))
    XCTAssertTrue(bundledIcon.isValid, "The compiled application icon must be decodable.")

    let runningIcon = try XCTUnwrap(NSApplication.shared.applicationIconImage)
    // AppKit returns a flattened snapshot whose physical size follows the
    // display scale (128 or 256 px). Compare at its native resolution so the
    // bundled ICNS selects the same bitmap instead of another size variant.
    let size = try XCTUnwrap(runningIcon.representations.map { $0.pixelsWide }.filter { $0 > 0 }.max())
    let expected = try rasterize(bundledIcon, size: size)
    let actual = try rasterize(runningIcon, size: size)
    let maxChannelDifference = zip(expected, actual).map { abs(Int($0.0) - Int($0.1)) }.max() ?? 0

    // The AppKit snapshot round trip can round a color channel by 1/255 when
    // converting premultiplied alpha. Every channel must still match within
    // that single quantization step; a placeholder or old icon fails this.
    if maxChannelDifference > 1 {
      for (name, image) in [("Bundled icon", bundledIcon), ("Running icon", runningIcon)] {
        let attachment = XCTAttachment(image: image)
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
      }
    }
    XCTAssertLessThanOrEqual(
      maxChannelDifference, 1,
      "The running application's icon differs from its bundled icon at \(size) px."
    )
  }

  func testBundleHasNoQuarantineAttributesAndValidFrameworkSymlinks() throws {
    let fileManager = FileManager.default
    let bundleURL = Bundle.main.bundleURL
    var quarantinedPaths: [String] = []

    var urlsToInspect = [bundleURL]
    let enumerator = try XCTUnwrap(
      fileManager.enumerator(at: bundleURL, includingPropertiesForKeys: [.isSymbolicLinkKey])
    )
    for case let itemURL as URL in enumerator {
      urlsToInspect.append(itemURL)
    }

    for itemURL in urlsToInspect {
      let hasQuarantine = itemURL.withUnsafeFileSystemRepresentation { path -> Bool in
        guard let path else { return false }
        return getxattr(path, "com.apple.quarantine", nil, 0, 0, XATTR_NOFOLLOW) >= 0
      }
      if hasQuarantine {
        quarantinedPaths.append(itemURL.path)
      }
    }
    XCTAssertTrue(
      quarantinedPaths.isEmpty,
      "ITMS-91109: Found com.apple.quarantine on bundled items: \(quarantinedPaths)"
    )

    let frameworksURL = try XCTUnwrap(Bundle.main.privateFrameworksURL)
    let frameworks = try fileManager.contentsOfDirectory(
      at: frameworksURL,
      includingPropertiesForKeys: nil
    ).filter { $0.pathExtension == "framework" }

    XCTAssertTrue(
      frameworks.contains { $0.lastPathComponent == "objective_c.framework" },
      "Expected objective_c.framework inside Contents/Frameworks."
    )

    for frameworkURL in frameworks {
      let name = frameworkURL.lastPathComponent
      let currentLink = frameworkURL.appendingPathComponent("Versions/Current").path
      XCTAssertEqual(
        try fileManager.destinationOfSymbolicLink(atPath: currentLink),
        "A",
        "\(name)/Versions/Current must point to A."
      )

      let currentResources = frameworkURL.appendingPathComponent("Versions/Current/Resources").path
      if fileManager.fileExists(atPath: currentResources) {
        let resourcesLink = frameworkURL.appendingPathComponent("Resources").path
        XCTAssertEqual(
          try fileManager.destinationOfSymbolicLink(atPath: resourcesLink),
          "Versions/Current/Resources",
          "ITMS-90291: \(name)/Resources must point to Versions/Current/Resources."
        )
      }

      let binaryName = frameworkURL.deletingPathExtension().lastPathComponent
      let currentBinary = frameworkURL.appendingPathComponent("Versions/Current/\(binaryName)").path
      if fileManager.fileExists(atPath: currentBinary) {
        let binaryLink = frameworkURL.appendingPathComponent(binaryName).path
        XCTAssertEqual(
          try fileManager.destinationOfSymbolicLink(atPath: binaryLink),
          "Versions/Current/\(binaryName)",
          "\(name)/\(binaryName) must point to Versions/Current/\(binaryName)."
        )
      }
    }
  }

  private func rasterize(_ image: NSImage, size: Int) throws -> Data {
    let bitmap = try XCTUnwrap(NSBitmapImageRep(
      bitmapDataPlanes: nil,
      pixelsWide: size,
      pixelsHigh: size,
      bitsPerSample: 8,
      samplesPerPixel: 4,
      hasAlpha: true,
      isPlanar: false,
      colorSpaceName: .deviceRGB,
      bytesPerRow: size * 4,
      bitsPerPixel: 32
    ))
    let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
    let bounds = NSRect(x: 0, y: 0, width: size, height: size)
    context.cgContext.clear(bounds)

    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    image.draw(in: bounds, from: .zero, operation: .copy, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()

    return Data(bytes: try XCTUnwrap(bitmap.bitmapData), count: bitmap.bytesPerRow * size)
  }
}
