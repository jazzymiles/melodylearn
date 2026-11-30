import FlutterMacOS
import CoreMIDI
import AVFAudio
import AVFoundation
import CoreAudio

public class FlutterMidiProPlugin: NSObject, FlutterPlugin {
  private var audioEngines: [Int: AVAudioEngine] = [:]
  private var soundfontIndex = 1
  private var soundfontSamplers: [Int: AVAudioUnitSampler] = [:]
  private var soundfontURLs: [Int: URL] = [:]
  private var metronomeEngine: AVAudioEngine?
  private var metronomePlayer: AVAudioPlayerNode?
  private var accentClickBuffer: AVAudioPCMBuffer?
  private var regularClickBuffer: AVAudioPCMBuffer?

  private func ensureMetronomeReady() -> Bool {
    if let engine = metronomeEngine, engine.isRunning, metronomePlayer != nil {
      return true
    }
    guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1) else {
      return false
    }
    if accentClickBuffer == nil {
      accentClickBuffer = Self.makeWoodblockBuffer(format: format, frequency: 1080, amplitude: 0.42)
      regularClickBuffer = Self.makeWoodblockBuffer(format: format, frequency: 780, amplitude: 0.28)
    }
    let engine = metronomeEngine ?? AVAudioEngine()
    let player = metronomePlayer ?? AVAudioPlayerNode()
    if metronomePlayer == nil {
      engine.attach(player)
      engine.connect(player, to: engine.mainMixerNode, format: format)
      metronomeEngine = engine
      metronomePlayer = player
    }
    do {
      if !engine.isRunning {
        try engine.start()
      }
      if !player.isPlaying {
        player.play()
      }
      return true
    } catch {
      return false
    }
  }

  private static func makeWoodblockBuffer(
    format: AVAudioFormat,
    frequency: Double,
    amplitude: Float
  ) -> AVAudioPCMBuffer? {
    let sampleRate = format.sampleRate
    let duration = 0.032
    let frameCount = AVAudioFrameCount(sampleRate * duration)
    guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount),
          let channel = buffer.floatChannelData?[0] else {
      return nil
    }
    buffer.frameLength = frameCount
    let attack = 0.0015
    for frame in 0..<Int(frameCount) {
      let t = Double(frame) / sampleRate
      let envAttack = t < attack ? 0.5 * (1.0 - cos(.pi * t / attack)) : 1.0
      let envDecay = exp(-t * 120.0)
      let fundamental = sin(2.0 * .pi * frequency * t)
      let overtone = sin(2.0 * .pi * frequency * 2.32 * t) * exp(-t * 240.0)
      let sample = envAttack * envDecay * (0.78 * fundamental + 0.22 * overtone)
      channel[frame] = Float(sample) * amplitude
    }
    return buffer
  }

  public static func register(with registrar: FlutterPluginRegistrar) {
    let channel = FlutterMethodChannel(name: "flutter_midi_pro", binaryMessenger: registrar.messenger)
    let instance = FlutterMidiProPlugin()
    registrar.addMethodCallDelegate(instance, channel: channel)
  }

  public func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    switch call.method {
    case "loadSoundfont":
      guard let args = call.arguments as? [String: Any],
            let path = args["path"] as? String,
            let bank = args["bank"] as? Int,
            let program = args["program"] as? Int else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid arguments for loadSoundfont", details: nil))
        return
      }
      let url = URL(fileURLWithPath: path)
      let sampler = AVAudioUnitSampler()
      let audioEngine = AVAudioEngine()
      audioEngine.attach(sampler)
      audioEngine.connect(sampler, to: audioEngine.mainMixerNode, format: nil)
      do {
        try audioEngine.start()
      } catch {
        audioEngine.detach(sampler)
        result(FlutterError(code: "AUDIO_ENGINE_START_FAILED", message: "Failed to start audio engine: \(error.localizedDescription)", details: nil))
        return
      }
      let isPercussion = bank == 128
      let bankMSB = UInt8(isPercussion ? kAUSampler_DefaultPercussionBankMSB : kAUSampler_DefaultMelodicBankMSB)
      let bankLSB = UInt8(clamping: isPercussion ? 0 : bank)
      do {
        try sampler.loadSoundBankInstrument(
          at: url,
          program: UInt8(clamping: program),
          bankMSB: bankMSB,
          bankLSB: bankLSB
        )
      } catch {
        audioEngine.stop()
        audioEngine.detach(sampler)
        result(FlutterError(code: "SOUND_FONT_LOAD_FAILED", message: "Failed to load soundfont at \(path): \(error.localizedDescription)", details: nil))
        return
      }
      let assignedId = soundfontIndex
      soundfontSamplers[assignedId] = sampler
      soundfontURLs[assignedId] = url
      audioEngines[assignedId] = audioEngine
      soundfontIndex += 1
      result(assignedId)

    case "selectInstrument":
      guard let args = call.arguments as? [String: Any],
            let sfId = args["sfId"] as? Int,
            let channel = args["channel"] as? Int,
            (0...15).contains(channel),
            let bank = args["bank"] as? Int,
            let program = args["program"] as? Int else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid arguments for selectInstrument", details: nil))
        return
      }
      guard let soundfontSampler = soundfontSamplers[sfId],
            let soundfontUrl = soundfontURLs[sfId] else {
        result(FlutterError(code: "SOUND_FONT_NOT_FOUND", message: "Soundfont not found", details: nil))
        return
      }
      let isPercussion = bank == 128 || channel == 9
      let bankMSB = UInt8(isPercussion ? kAUSampler_DefaultPercussionBankMSB : kAUSampler_DefaultMelodicBankMSB)
      let bankLSB = UInt8(clamping: isPercussion ? 0 : bank)
      do {
        try soundfontSampler.loadSoundBankInstrument(
          at: soundfontUrl,
          program: UInt8(clamping: program),
          bankMSB: bankMSB,
          bankLSB: bankLSB
        )
      } catch {
        result(FlutterError(code: "SOUND_FONT_LOAD_FAILED", message: "Failed to load soundfont: \(error.localizedDescription)", details: nil))
        return
      }
      soundfontSampler.sendProgramChange(
        UInt8(clamping: program),
        bankMSB: bankMSB,
        bankLSB: bankLSB,
        onChannel: UInt8(channel)
      )
      result(nil)

    case "playNote":
      guard let args = call.arguments as? [String: Any],
            let channel = args["channel"] as? Int,
            (0...15).contains(channel),
            let note = args["key"] as? Int,
            (0...127).contains(note),
            let velocity = args["velocity"] as? Int,
            let sfId = args["sfId"] as? Int else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid arguments for playNote", details: nil))
        return
      }
      guard let soundfontSampler = soundfontSamplers[sfId] else {
        result(FlutterError(code: "SOUND_FONT_NOT_FOUND", message: "Soundfont not found", details: nil))
        return
      }
      soundfontSampler.startNote(
        UInt8(note),
        withVelocity: UInt8(max(0, min(127, velocity))),
        onChannel: UInt8(channel)
      )
      result(nil)

    case "stopNote":
      guard let args = call.arguments as? [String: Any],
            let channel = args["channel"] as? Int,
            (0...15).contains(channel),
            let note = args["key"] as? Int,
            (0...127).contains(note),
            let sfId = args["sfId"] as? Int else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid arguments for stopNote", details: nil))
        return
      }
      guard let soundfontSampler = soundfontSamplers[sfId] else {
        result(FlutterError(code: "SOUND_FONT_NOT_FOUND", message: "Soundfont not found", details: nil))
        return
      }
      soundfontSampler.stopNote(UInt8(note), onChannel: UInt8(channel))
      result(nil)

    case "stopAllNotes":
      guard let args = call.arguments as? [String: Any],
            let sfId = args["sfId"] as? Int else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid arguments for stopAllNotes", details: nil))
        return
      }
      guard let sampler = soundfontSamplers[sfId] else {
        result(FlutterError(code: "SOUND_FONT_NOT_FOUND", message: "Soundfont not found", details: nil))
        return
      }
      for channel: UInt8 in 0...15 {
        sampler.sendController(64, withValue: 0, onChannel: channel)
        sampler.sendController(120, withValue: 0, onChannel: channel)
      }
      result(nil)

    case "controlChange":
      guard let args = call.arguments as? [String: Any],
            let sfId = args["sfId"] as? Int,
            let channel = args["channel"] as? Int,
            (0...15).contains(channel),
            let controller = args["controller"] as? Int,
            (0...127).contains(controller),
            let value = args["value"] as? Int else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid arguments for controlChange", details: nil))
        return
      }
      guard let sampler = soundfontSamplers[sfId] else {
        result(FlutterError(code: "SOUND_FONT_NOT_FOUND", message: "Soundfont/channel not found", details: nil))
        return
      }
      sampler.sendController(
        UInt8(controller),
        withValue: UInt8(max(0, min(127, value))),
        onChannel: UInt8(channel)
      )
      result(nil)

    case "unloadSoundfont":
      guard let args = call.arguments as? [String: Any],
            let sfId = args["sfId"] as? Int else {
        result(FlutterError(code: "INVALID_ARGUMENTS", message: "Invalid arguments for unloadSoundfont", details: nil))
        return
      }
      guard soundfontSamplers[sfId] != nil else {
        result(FlutterError(code: "SOUND_FONT_NOT_FOUND", message: "Soundfont not found", details: nil))
        return
      }
      audioEngines[sfId]?.stop()
      audioEngines.removeValue(forKey: sfId)
      soundfontSamplers.removeValue(forKey: sfId)
      soundfontURLs.removeValue(forKey: sfId)
      result(nil)

    case "playMetronomeClick":
      let args = call.arguments as? [String: Any]
      let accent = (args?["accent"] as? Bool) ?? false
      if ensureMetronomeReady(),
         let player = metronomePlayer,
         let buffer = accent ? accentClickBuffer : regularClickBuffer {
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !player.isPlaying {
          player.play()
        }
      }
      result(nil)

    case "dispose":
      metronomePlayer?.stop()
      metronomeEngine?.stop()
      metronomePlayer = nil
      metronomeEngine = nil
      audioEngines.values.forEach { $0.stop() }
      audioEngines.removeAll()
      soundfontSamplers.removeAll()
      soundfontURLs.removeAll()
      result(nil)

    default:
      result(FlutterMethodNotImplemented)
    }
  }
}
