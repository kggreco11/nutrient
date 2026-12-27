import AVFoundation
import Foundation

final class NativeBackend {
  var calls = 0
  func bootstrap() {}
  func request(_ payload: [String: Any], path: String = "/api/chat") async throws -> Data {
    let messages = payload["messages"] as! [[String: String]]
    precondition(messages.last?["content"]?.lowercased().contains("half the rice") == true)
    calls += 1
    if calls == 1 { throw URLError(.timedOut) }
    return Data(
      #"{"reply":"Half the rice","proposal":[{"food":{"id":"test-rice","name":"Rice","serving":"100 g","values":{},"calories":130},"quantity":1}]}"#
        .utf8)
  }
}

@main struct VoiceChecks {
  static func clip(_ url: URL) throws -> MealAudio {
    let file = try AVAudioFile(forReading: url)
    let format = file.processingFormat
    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 1024)!
    let audio = MealAudio(rate: format.sampleRate)
    while file.framePosition < file.length {
      try file.read(into: buffer)
      audio.append(buffer)
    }
    return audio
  }

  @MainActor static func main() async throws {
    let args = CommandLine.arguments
    let root = URL(fileURLWithPath: args[1])
    let model = args[2]
    let seed = URL(fileURLWithPath: args[3])
    let db = URL(fileURLWithPath: args[4])
    let recognizer = MealRecognizer.shared
    for file in ["noise-only.wav", "silence.wav"] {
      do {
        _ = try await recognizer.transcribe(
          clip(root.appendingPathComponent(file)), modelPath: model)
        fatalError("Non-speech produced a transcript")
      } catch { precondition(String(describing: error) == "unclear") }
    }
    if args.count == 6 {
      let suite = URL(fileURLWithPath: args[5])
      for file in try FileManager.default.contentsOfDirectory(atPath: suite.path).sorted()
      where file.hasSuffix("-clean.wav") || file.hasSuffix("-noise.wav") {
        let start = Date()
        let audio = try clip(suite.appendingPathComponent(file))
        let result = try? await recognizer.transcribe(audio, modelPath: model)
        print("ASR", file, Date().timeIntervalSince(start), result ?? "", separator: "\t")
      }
    }
    let request = try clip(root.appendingPathComponent("Samantha-repeat-clean.wav"))
    let cancelled = Task { try await recognizer.transcribe(request, modelPath: model) }
    cancelled.cancel()
    do {
      _ = try await cancelled.value
      fatalError("Cancellation ignored")
    } catch is CancellationError {}
    for file in ["Samantha-repeat-clean.wav", "Daniel-repeat-noise.wav", "repeat-48k.wav"] {
      let start = Date()
      let text = try await recognizer.transcribe(
        clip(root.appendingPathComponent(file)), modelPath: model)
      print("Decoded", file, Date().timeIntervalSince(start), text)
      precondition(text.lowercased().contains("half the rice"))
      let url = db.appendingPathComponent(UUID().uuidString)
      defer { try? FileManager.default.removeItem(at: url) }
      let store = NutrientStore(seedURL: seed, storageURL: url, mirrorPreferences: false)
      await store.send(text)
      precondition(store.chatError != nil && store.history.count == 1)
      await store.send(text, retry: true)
      await store.send(text, retry: true)
      precondition(store.backend.calls == 2 && store.history.count == 2)
      precondition(store.pending.count == 1 && store.day.entries.isEmpty)
      store.log(store.pending, meal: "Lunch")
      store.log(store.pending, meal: "Lunch")
      let reopened = NutrientStore(seedURL: seed, storageURL: url, mirrorPreferences: false)
      precondition(reopened.day.entries.count == 1 && reopened.day.entries.first?.quantity == 1)
      precondition(reopened.pending.isEmpty && reopened.error == nil)
    }
    print(
      "PASS: offline decoding, non-speech, cancellation, mock retry, confirmation and diary reload")
  }
}
