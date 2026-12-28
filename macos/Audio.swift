import AVFoundation
import Foundation

#if NATIVE_TESTS
let sandbox=FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
let resources=URL(fileURLWithPath:ProcessInfo.processInfo.environment["TINYWHIS_TEST_RESOURCES"]!)
let dictionary=sandbox.appendingPathComponent("dictionary.txt")
#else
let resources = Bundle.main.resourceURL!
#if MINI
let dictionary = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  .appendingPathComponent("TinyWhis Mini/dictionary.txt")
#else
let dictionary = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
  .appendingPathComponent("TinyWhis/dictionary.txt")

#endif
#endif
#if !MINI
let worker=resources.appendingPathComponent("engine")
#endif
func saveWords(_ text: String) throws {
  let dir = dictionary.deletingLastPathComponent()
  try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
  let tmp = dir.appendingPathComponent(UUID().uuidString)
  defer { try? FileManager.default.removeItem(at: tmp) }
  try text.write(to: tmp, atomically: true, encoding: .utf8)
  try validateWords(tmp)
  try text.write(to: dictionary, atomically: true, encoding: .utf8)
}
func validateWords(_ tmp:URL) throws {
  #if MINI
  try checkSystemWords(String(contentsOf: tmp, encoding: .utf8))
  #else
  let p = Process()
  let errors = Pipe()
  p.executableURL = worker
  p.arguments = ["--check", tmp.path]
  p.standardError = errors
  try p.run()
  p.waitUntilExit()
  if p.terminationStatus != 0 {
    throw NSError(
      domain: "dictionary", code: 1,
      userInfo: [
        NSLocalizedDescriptionKey: String(
          decoding: errors.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
      ])
  }
  #endif
}

final class Capture {
  let audio = AVAudioEngine()
  #if MINI
  var speech: SystemSpeech?
  #else
  let task = Process(), input = Pipe(), output = Pipe()
  let queue = DispatchQueue(label: "tinywhis.frames")
  #endif
  let slots = DispatchSemaphore(value: 40)
  var tapped = false
  var callback: ([String: Any]) -> Void = { _ in }
  func emit(_ data: [String: Any]) {
    DispatchQueue.main.async { self.callback(data) }
  }
  func start(voice: Bool, language: String, terminal: Bool, models: ModelSettings, literal: Bool = false, meterOnly: Bool = false) throws {
    let node = audio.inputNode
    var leveler = MicrophoneLeveler()
    let source = node.outputFormat(forBus: 0)
    guard source.sampleRate > 0, source.channelCount > 0,
      let dest = AVAudioFormat(standardFormatWithSampleRate: 16000, channels: 1),
      let converter = AVAudioConverter(from: source, to: dest)
    else {
      throw NSError(
        domain: "Audio", code: 1,
        userInfo: [NSLocalizedDescriptionKey: "Check your microphone input."])
    }
    #if MINI
    if !meterOnly {
      speech = try SystemSpeech(language: language, punctuate: !terminal && !literal) { [weak self] in self?.emit($0) }
    }
    #else
    if !meterOnly { try startWorker(models, terminal: terminal, language: language, literal:literal) }
    #endif
    var peak: Float = 0
    var frames = 0
    node.installTap(onBus: 0, bufferSize: 2048, format: source) { [weak self] buf, _ in
      guard let self else { return }
      guard self.slots.wait(timeout: .now()) == .success else {
        self.emit(["error": "Audio overloaded. Try again."])
        return
      }
      defer { self.slots.signal() }
      let capacity = AVAudioFrameCount(Double(buf.frameLength) * 16000 / source.sampleRate) + 128
      guard let pcm = AVAudioPCMBuffer(pcmFormat: dest, frameCapacity: capacity) else { return }
      var supplied = false
      var error: NSError?
      let status = converter.convert(to: pcm, error: &error) { _, flag in
        if supplied {
          flag.pointee = .noDataNow
          return nil
        }
        supplied = true
        flag.pointee = .haveData
        return buf
      }
      guard status != .error, let data = pcm.floatChannelData?[0] else {
        self.emit(["error": "Microphone conversion failed."])
        return
      }
      let count = Int(pcm.frameLength)
      let rawPeak = UnsafeBufferPointer(start: data, count: count).reduce(Float(0)) { max($0, abs($1)) }
      if voice { leveler.process(UnsafeMutableBufferPointer(start: data, count: count)) }
      var peaks = [Double]()
      for sample in UnsafeBufferPointer(start: data, count: count) {
        peak = max(peak, abs(sample))
        frames += 1
        if frames == 160 {
          peaks.append(Double(peak))
          peak = 0
          frames = 0
        }
      }
      if !peaks.isEmpty { self.emit(["peaks": peaks, "inputPeak": Double(rawPeak)]) }
      if meterOnly { return }
      #if MINI
      if count > 0 { self.speech?.request.append(pcm) }
      #else
      let block = Data(bytes: data, count: count * 4)
      guard self.slots.wait(timeout: .now()) == .success else {
        self.emit(["error": "Recording buffer full."])
        return
      }
      self.queue.async {
        defer { self.slots.signal() }
        do { try self.input.fileHandleForWriting.write(contentsOf: block) } catch {
          self.emit(["error": "Audio stream interrupted."])
        }
      }
      #endif
    }
    tapped = true
    try audio.start()
  }
  #if !MINI
  private func startWorker(_ models: ModelSettings, terminal: Bool, language: String, literal:Bool) throws {
    task.executableURL = worker
    task.arguments =
      [resources.appendingPathComponent("models").path, dictionary.path]

    task.environment = ProcessInfo.processInfo.environment.merging(models.environment) { _, value in value }
    task.arguments! += try models.arguments(terminal: terminal || literal)
    if literal {task.arguments! += ["--verbatim"]}
    if terminal { task.arguments! += ["--terminal"] }
    if !language.isEmpty { task.arguments! += ["--language", language] }
    task.standardInput = input
    task.standardOutput = output
    try task.run()
    DispatchQueue.global(qos: .userInitiated).async {
      var pending = Data()
      var finished = false
      while true {
        let part = self.output.fileHandleForReading.availableData
        if part.isEmpty { break }
        pending.append(part)
        while let i = pending.firstIndex(of: 10) {
          if let obj = try? JSONSerialization.jsonObject(with: pending[..<i]) as? [String: Any] {
            if obj["final"] != nil { finished = true }
            self.emit(obj)
          }
          pending.removeSubrange(...i)
        }
      }
      if !finished { self.emit(["error": "Decoder stopped. Check the installed models."]) }
    }
  }

  #endif
  func stop(cancel: Bool) {
    if tapped {
      audio.inputNode.removeTap(onBus: 0)
      tapped = false
      audio.stop()
    }
    #if MINI
    if cancel { speech?.task.cancel() } else { speech?.request.endAudio() }
    #else
    if cancel && task.isRunning {
      let pid=task.processIdentifier
      if getpgid(pid)==pid { kill(-pid,SIGTERM) } else { task.terminate() }
    }
    queue.async { try? self.input.fileHandleForWriting.close() }
    #endif
  }
}
