import CoreMIDI
import FlutterMacOS

final class MIDIOutput: NSObject, FlutterPlugin {
  private var client = MIDIClientRef()
  private var source = MIDIEndpointRef()
  private var heldNotes: [Int: Int] = [:]
  private var sustainedChannels: Set<Int> = []

  static func register(with registrar: FlutterPluginRegistrar) {
    let output = MIDIOutput()
    let channel = FlutterMethodChannel(
      name: "melodylearn/midi_output", binaryMessenger: registrar.messenger
    )
    registrar.addApplicationDelegate(output)
    registrar.addMethodCallDelegate(output, channel: channel)
  }

  override init() {
    super.init()
    let name = "MelodyLearn" as CFString
    var status = MIDIClientCreateWithBlock(name, &client, nil)
    if status == noErr {
      status = MIDISourceCreateWithProtocol(client, name, ._1_0, &source)
    }
    guard status == noErr else {
      NSLog("Unable to create MelodyLearn MIDI source (CoreMIDI %d)", status)
      close()
      return
    }

    // DAWs can remember the endpoint across launches, even if its runtime reference changes.
    let defaults = UserDefaults.standard
    let key = "midiOutputSourceUniqueID"
    if let previous = defaults.object(forKey: key) as? NSNumber {
      // A second running copy can use the ID assigned by CoreMIDI for this session.
      _ = MIDIObjectSetIntegerProperty(source, kMIDIPropertyUniqueID, previous.int32Value)
      return
    }
    var current = MIDIUniqueID()
    if MIDIObjectGetIntegerProperty(source, kMIDIPropertyUniqueID, &current) == noErr {
      defaults.set(current, forKey: key)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "sourceId":
      // flutter_midi_command embeds this live endpoint reference in its virtual-device ID.
      result(source == 0 ? nil : String(source))
    case "send":
      guard let bytes = call.arguments as? FlutterStandardTypedData,
            bytes.type == .uInt8, let word = Self.messageWord(bytes.data) else {
        result(FlutterError(code: "invalid_midi_message", message: "Expected one short MIDI message.", details: nil))
        return
      }
      guard source != 0 else {
        result(FlutterError(code: "midi_output_unavailable", message: "The MIDI source is unavailable.", details: nil))
        return
      }
      let status = publish(word)
      if status == noErr {
        rememberState(word)
        result(nil)
      } else {
        result(FlutterError(code: "midi_output_failed", message: "CoreMIDI could not send the message.", details: status))
      }
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // A MIDI 1.0 channel voice or system message fits in one group-zero Universal MIDI Packet.
  private static func messageWord(_ bytes: Data) -> UInt32? {
    guard let status = bytes.first else { return nil }
    let size: Int
    switch status {
    case 0x80...0xBF, 0xE0...0xEF, 0xF2: size = 3
    case 0xC0...0xDF, 0xF1, 0xF3: size = 2
    case 0xF6, 0xF8, 0xFA...0xFC, 0xFE, 0xFF: size = 1
    default: return nil
    }
    guard bytes.count == size, bytes.dropFirst().allSatisfy({ $0 < 0x80 }) else { return nil }
    var word: UInt32 = status < 0xF0 ? 0x20000000 : 0x10000000
    for (index, byte) in bytes.enumerated() {
      word |= UInt32(byte) << (16 - 8 * index)
    }
    return word
  }

  private func publish(_ word: UInt32) -> OSStatus {
    // For virtual sources CoreMIDI requires a host timestamp, including for immediate delivery.
    var events = MIDIEventList()
    events.protocol = ._1_0
    events.numPackets = 1
    events.packet.timeStamp = mach_absolute_time()
    events.packet.wordCount = 1
    events.packet.words.0 = word
    return MIDIReceivedEventList(source, &events)
  }

  private func rememberState(_ word: UInt32) {
    let status = Int((word >> 16) & 0xFF)
    let channel = status & 0x0F
    let data1 = Int((word >> 8) & 0x7F)
    let data2 = Int(word & 0x7F)
    let key = (channel << 7) | data1
    switch status {
    case 0x90...0x9F where data2 != 0:
      heldNotes[key, default: 0] += 1
    case 0x80...0x9F: // Note Off, including Note On with zero velocity.
      if let count = heldNotes[key] {
        if count == 1 { heldNotes.removeValue(forKey: key) } else { heldNotes[key] = count - 1 }
      }
    case 0xB0...0xBF:
      switch data1 {
      case 64:
        if data2 >= 64 { sustainedChannels.insert(channel) } else { sustainedChannels.remove(channel) }
      case 121:
        sustainedChannels.remove(channel)
      case 120, 123...127:
        heldNotes = heldNotes.filter { $0.key >> 7 != channel }
      default:
        break
      }
    case 0xFF:
      heldNotes.removeAll()
      sustainedChannels.removeAll()
    default:
      break
    }
  }

  func handleWillTerminate(_ notification: Notification) {
    close()
  }

  deinit {
    close()
  }

  private func close() {
    if source != 0 {
      // A DAW may keep sounding its instrument after a virtual source disappears.
      for (key, count) in heldNotes {
        let channel = UInt32(key >> 7)
        let note = UInt32(key & 0x7F)
        for _ in 0..<count { _ = publish(0x20800000 | (channel << 16) | (note << 8)) }
      }
      for channel in sustainedChannels {
        _ = publish(0x20B04000 | UInt32(channel) << 16)
      }
      heldNotes.removeAll()
      sustainedChannels.removeAll()
      MIDIEndpointDispose(source)
      source = 0
    }
    if client != 0 {
      MIDIClientDispose(client)
      client = 0
    }
  }
}
