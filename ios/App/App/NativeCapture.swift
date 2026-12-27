import AVFoundation
import Vision
import SwiftUI
#if canImport(whisper)
  import whisper
#endif

final class MealAudio: @unchecked Sendable {
  private let lock = NSLock()
  private let rate: Double
  private var samples: [Float] = []
  private var invalid = false

  init(rate: Double) {
    self.rate = rate
    samples.reserveCapacity(Int(rate * 30))
  }

  func append(_ buffer: AVAudioPCMBuffer) {
    lock.lock()
    defer { lock.unlock() }
    guard !invalid, let channel = buffer.floatChannelData?[0],
      buffer.format.sampleRate == rate, buffer.stride == 1
    else {
      invalid = true
      return
    }
    let count = min(Int(buffer.frameLength), Int(rate * 30) - samples.count)
    if count > 0 { samples.append(contentsOf: UnsafeBufferPointer(start: channel, count: count)) }
  }

  var meter: (seconds: Int, levels: [Float]) {
    let step = max(1, Int(rate * 0.06))
    lock.lock()
    let end = samples.count
    let recent = Array(samples.suffix(64 * step))
    lock.unlock()
    var levels: [Float] = []
    for start in stride(from: 0, to: recent.count, by: step) {
      let frame = recent[start..<min(start + step, recent.count)]
      let power = frame.reduce(Float.zero) { $0 + $1 * $1 } / Float(frame.count)
      levels.append(min(1, pow(power, 0.36) * 3.4))
    }
    return (Int(Double(end) / rate), levels)
  }

  func resampled() throws -> [Float] {
    lock.lock()
    let frames = samples
    let failed = invalid
    lock.unlock()
    guard !failed else { throw VoiceFailure.interrupted }
    let window = max(1, Int(rate / 50))
    let energies = (0..<(frames.count / window)).map { index -> Float in
      let start = index * window
      return frames[start..<(start + window)].reduce(Float.zero) { $0 + $1 * $1 } / Float(window)
    }.sorted()
    guard energies.count >= 12,
      energies[(energies.count - 1) * 95 / 100] > max(0.000001, 4 * energies[energies.count / 4]) else {
      throw VoiceFailure.unclear
    }
    if rate == 16000 { return frames }
    let count = AVAudioFrameCount(frames.count)
    guard let source = AVAudioFormat(standardFormatWithSampleRate: rate, channels: 1),
      let target = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1),
      let converter = AVAudioConverter(from: source, to: target),
      let input = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: count),
      let output = AVAudioPCMBuffer(pcmFormat: target, frameCapacity: AVAudioFrameCount(ceil(Double(count) * 16000 / rate)) + 1024),
      let channel = input.floatChannelData?[0], let mono = output.floatChannelData?[0]
    else { throw VoiceFailure.decode }
    input.frameLength = count
    frames.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: frames.count) }
    var supplied = false
    var error: NSError?
    let status = converter.convert(to: output, error: &error) { _, state in
      if supplied {
        state.pointee = .endOfStream
        return nil
      }
      supplied = true
      state.pointee = .haveData
      return input
    }
    guard status != .error, output.frameLength > 0 else { throw VoiceFailure.decode }
    return Array(UnsafeBufferPointer(start: mono, count: Int(output.frameLength)))
  }
}

private enum VoiceFailure: String, Error {
  case unavailable = "Offline voice input isn’t available in this build. Type your message instead."
  case interrupted = "Recording interrupted. Nothing sent. Try again or type."
  case unclear = "No clear speech detected. Try again closer to the microphone or type."
  case decode = "Couldn’t transcribe that recording. Try again or type."
}

actor MealRecognizer {
  static let shared = MealRecognizer()
  static var model: String? {
    #if canImport(whisper)
      return Bundle.main.path(forResource: "MealVoice", ofType: "bin")
    #else
      return nil
    #endif
  }

  func transcribe(_ audio: MealAudio, modelPath: String? = MealRecognizer.model) throws -> String {
    #if canImport(whisper)
      try Task.checkCancellation()
      let samples = try audio.resampled()
      var config = whisper_context_default_params()
      config.use_gpu = false
      guard let path = modelPath,
        let context = whisper_init_from_file_with_params(path, config)
      else { throw VoiceFailure.unavailable }
      defer { whisper_free(context) }
      try Task.checkCancellation()
      var params = whisper_full_default_params(WHISPER_SAMPLING_GREEDY)
      params.no_context = true
      params.suppress_nst = true
      params.print_progress = false
      params.print_realtime = false
      params.print_timestamps = false
      params.print_special = false
      params.n_threads = 3
      params.abort_callback = { _ in Task.isCancelled }
      let vocabulary = "My food diary. Meals, ingredients, serving sizes and quantities."
      let result = vocabulary.withCString { prompt in
        params.initial_prompt = prompt
        return samples.withUnsafeBufferPointer {
          whisper_full(context, params, $0.baseAddress, Int32($0.count))
        }
      }
      try Task.checkCancellation()
      guard result == 0 else { throw VoiceFailure.decode }
      var text = ""
      for index in 0..<whisper_full_n_segments(context) {
        guard whisper_full_get_segment_no_speech_prob(context, index) < 0.6,
          let part = whisper_full_get_segment_text(context, index)
        else { throw VoiceFailure.unclear }
        text += String(cString: part)
      }
      guard text.rangeOfCharacter(from: .alphanumerics) != nil,
        !text.localizedCaseInsensitiveContains(vocabulary) else { throw VoiceFailure.unclear }
      return text.trimmingCharacters(in: .whitespacesAndNewlines)
    #else
      throw VoiceFailure.unavailable
    #endif
  }
}

@MainActor final class MealVoice: ObservableObject {
  enum Phase: String {
    case idle = ""
    case requesting = "Checking microphone access…"
    case listening = "Listening…"
    case decoding = "Transcribing…"
  }
  @Published private(set) var phase = Phase.idle
  @Published var error: String?
  private var engine: AVAudioEngine?
  private var audio: MealAudio?
  private var work: Task<Void, Never>?
  private var sessionActive = false
  var meter: (seconds: Int, levels: [Float]) { audio?.meter ?? (0, []) }

  #if DEBUG && targetEnvironment(simulator)
    func loadFixture(_ url: URL) throws {
      let file = try AVAudioFile(forReading: url)
      let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: 1024)!
      let clip = MealAudio(rate: file.processingFormat.sampleRate)
      while file.framePosition < file.length {
        try file.read(into: buffer)
        clip.append(buffer)
      }
      audio = clip
      phase = .listening
    }
  #endif

  func start(reviewAtLimit: @escaping @MainActor (String) async -> Void) {
    guard phase == .idle else { return }
    guard MealRecognizer.model != nil else {
      error = VoiceFailure.unavailable.rawValue
      return
    }
    phase = .requesting
    work = Task {
      let allowed = await withCheckedContinuation { continuation in
        AVAudioApplication.requestRecordPermission { continuation.resume(returning: $0) }
      }
      guard !Task.isCancelled else { return }
      guard allowed else {
        cancel()
        error = "Allow microphone access in iPhone Settings or type your message."
        return
      }
      do {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement)
        try session.setActive(true)
        sessionActive = true
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { throw VoiceFailure.interrupted }
        let audio = MealAudio(rate: format.sampleRate)
        self.audio = audio
        self.engine = engine
        input.installTap(onBus: 0, bufferSize: 1024, format: format, block: Self.tap(audio))
        try engine.start()
        phase = .listening
      } catch {
        cancel()
        self.error = "Couldn’t start the microphone. Try again or type."
        return
      }
      do { try await Task.sleep(for: .seconds(30)) } catch { return }
      guard !Task.isCancelled else { return }
      stop(deliver: reviewAtLimit)
    }
  }

  private nonisolated static func tap(_ audio: MealAudio) -> AVAudioNodeTapBlock {
    { buffer, _ in audio.append(buffer) }
  }

  func stop(deliver: @escaping @MainActor (String) async -> Void) {
    guard phase == .listening, let audio else { return }
    work?.cancel()
    releaseMicrophone()
    phase = .decoding
    work = Task {
      do {
        let text = try await MealRecognizer.shared.transcribe(audio)
        guard !Task.isCancelled else { return }
        phase = .idle
        work = nil
        await deliver(text)
      } catch {
        guard !Task.isCancelled else { return }
        cancel()
        self.error = ((error as? VoiceFailure) ?? .decode).rawValue
      }
    }
  }

  func interrupt() {
    guard phase != .idle else { return }
    cancel()
    error = VoiceFailure.interrupted.rawValue
  }

  func cancel() {
    work?.cancel()
    work = nil
    releaseMicrophone()
    phase = .idle
  }

  private func releaseMicrophone() {
    engine?.stop()
    engine?.inputNode.removeTap(onBus: 0)
    engine = nil
    audio = nil
    if sessionActive {
      try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
      sessionActive = false
    }
  }
}

struct NativeScanner: UIViewControllerRepresentable {
  var scanned: (String) -> Void
  var failed: (String) -> Void
  func makeUIViewController(context: Context) -> ScannerController {
    let controller = ScannerController()
    controller.scanned = scanned
    controller.failed = failed
    return controller
  }
  func updateUIViewController(_ controller: ScannerController, context: Context) {}
  static func dismantleUIViewController(_ controller: ScannerController, coordinator: ()) {
    controller.stop()
  }
}
final class ScannerController: UIViewController, AVCaptureMetadataOutputObjectsDelegate {
  private let capture = AVCaptureSession()
  private let queue = DispatchQueue(label: "nutrient.camera")
  private var preview: AVCaptureVideoPreviewLayer?
  private var completed = false
  var scanned: ((String) -> Void)?
  var failed: ((String) -> Void)?
  override func viewDidLoad() {
    super.viewDidLoad()
    view.backgroundColor = .black
    AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
      guard let self else { return }
      guard granted else {
        DispatchQueue.main.async {
          self.failed?("Allow camera access in iPhone Settings, or enter the barcode.")
        }
        return
      }
      self.queue.async { self.configure() }
    }
  }
  private func configure() {
    guard let device = AVCaptureDevice.default(for: .video),
      let input = try? AVCaptureDeviceInput(device: device), capture.canAddInput(input)
    else {
      DispatchQueue.main.async { self.failed?("Camera is unavailable on this device.") }
      return
    }
    capture.addInput(input)
    let output = AVCaptureMetadataOutput()
    guard capture.canAddOutput(output) else { return }
    capture.addOutput(output)
    output.setMetadataObjectsDelegate(self, queue: .main)
    output.metadataObjectTypes = [.ean8, .ean13, .upce, .code128]
    DispatchQueue.main.async {
      let layer = AVCaptureVideoPreviewLayer(session: self.capture)
      layer.videoGravity = .resizeAspectFill
      layer.frame = self.view.bounds
      self.view.layer.addSublayer(layer)
      self.preview = layer
    }
    capture.startRunning()
  }
  override func viewDidLayoutSubviews() {
    super.viewDidLayoutSubviews()
    preview?.frame = view.bounds
  }
  func stop() { queue.async { if self.capture.isRunning { self.capture.stopRunning() } } }
  func metadataOutput(
    _ output: AVCaptureMetadataOutput, didOutput metadataObjects: [AVMetadataObject],
    from connection: AVCaptureConnection
  ) {
    guard !completed,
      let code = metadataObjects.compactMap({
        ($0 as? AVMetadataMachineReadableCodeObject)?.stringValue
      }).first
    else { return }
    completed = true
    stop()
    scanned?(code)
  }
}

// Capture stays native. Vision reads the photograph on-device; only recognized
// label text is sent to the same private service used by chat.
struct NativeLabelCamera: UIViewControllerRepresentable {
  var captured: (UIImage) -> Void
  var cancelled: () -> Void
  func makeCoordinator() -> Coordinator { Coordinator(self) }
  func makeUIViewController(context: Context) -> UIImagePickerController {
    let picker = UIImagePickerController()
    picker.sourceType = .camera
    picker.cameraCaptureMode = .photo
    picker.delegate = context.coordinator
    return picker
  }
  func updateUIViewController(_ controller: UIImagePickerController, context: Context) {}
  final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
    let parent: NativeLabelCamera
    init(_ parent: NativeLabelCamera) { self.parent = parent }
    func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { parent.cancelled() }
    func imagePickerController(_ picker: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
      if let image = info[.originalImage] as? UIImage { parent.captured(image) }
      else { parent.cancelled() }
    }
  }
}

struct NativeLabelDraft: Decodable {
  let name: String
  let serving: String
  let calories: Double?
  let values: [String: Double?]
}
struct NativeLabelResponse: Decodable { let label: NativeLabelDraft }

@MainActor final class NativeLabelReader: ObservableObject {
  @Published var busy = false
  @Published var stage = ""
  @Published var error: String?
  @Published var draft: NativeLabelDraft?
  private(set) var recognizedText = ""
  private var work: Task<Void, Never>?
  func cancel() { work?.cancel(); busy = false }
  func read(_ image: UIImage) {
    work?.cancel()
    busy = true
    error = nil
    stage = "Reading label…"
    // Normalize camera rotation before handing the pixels to Vision.
    let size = image.size
    let scale = min(1, 2400 / max(size.width, size.height))
    let format = UIGraphicsImageRendererFormat()
    format.scale = 1
    let normalized = UIGraphicsImageRenderer(size: CGSize(width: size.width * scale, height: size.height * scale), format: format).image { _ in
      image.draw(in: CGRect(origin: .zero, size: CGSize(width: size.width * scale, height: size.height * scale)))
    }
    guard let data = normalized.jpegData(compressionQuality: 0.9) else {
      busy = false; error = "Couldn’t read this photo. Try another."; return
    }
    work = Task {
      do {
        let text = try await Task.detached(priority: .userInitiated) {
          try Self.recognize(data)
        }.value
        try Task.checkCancellation()
        recognizedText = text
        try await convert(text)
      } catch is CancellationError { }
      catch { self.error = error.localizedDescription }
      if !Task.isCancelled { busy = false }
    }
  }
  func retry() {
    guard !busy, !recognizedText.isEmpty else { return }
    busy = true; error = nil
    work = Task {
      do { try await convert(recognizedText) }
      catch is CancellationError { }
      catch { self.error = error.localizedDescription }
      if !Task.isCancelled { busy = false }
    }
  }
  nonisolated static func recognize(_ data: Data) throws -> String {
    let request = VNRecognizeTextRequest()
    request.recognitionLevel = .accurate
    request.usesLanguageCorrection = false
    try VNImageRequestHandler(data: data).perform([request])
    return (request.results ?? []).compactMap { $0.topCandidates(1).first?.string }.joined(separator: "\n")
  }
  private func convert(_ text: String) async throws {
    guard text.trimmingCharacters(in: .whitespacesAndNewlines).count >= 10 else {
      throw NSError(domain: "Nutrient", code: 1, userInfo: [NSLocalizedDescriptionKey: "No readable label found. Get closer and photograph the full Nutrition Facts panel."])
    }
    stage = "Filling nutrition facts…"
    let data = try await NativeBackend().request(["text": text], path: "/api/label")
    try Task.checkCancellation()
    draft = try JSONDecoder().decode(NativeLabelResponse.self, from: data).label
  }
}
