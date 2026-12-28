import SwiftUI
import CryptoKit

struct WhisperWeights {
  let name: String
  let size: String
  let sha: String
  static let catalog = [
    WhisperWeights(name:"base", size:"148 MB", sha:"60ed5bc3dd14eea856493d334349b405782ddcaf0028d4b5df4088345fba2efe"),
    WhisperWeights(name:"tiny", size:"78 MB", sha:"be07e048e1e599ad46341c8d2a135645097a538221678b7acdd1b1919c6e1b21"),
    WhisperWeights(name:"small", size:"488 MB", sha:"1be3a9b2063867b937e64e2ec7483364a79917e157fa98c5d94b5c1fffea987b"),
    WhisperWeights(name:"large-v3-turbo-q5_0", size:"574 MB", sha:"394221709cd5ad1f40c46e6031ca61bce88931e6e088c188294c6d5a55ffa7e2")
  ]
  var filename: String { "ggml-\(name).bin" }
  var file: URL { ModelFiles.root.appendingPathComponent(filename) }
}

enum ModelFiles {
  static let root = dictionary.deletingLastPathComponent().appendingPathComponent("Providers")
  static func valid(_ file: URL, sha: String) async -> Bool {
    guard let data = try? Data(contentsOf: file, options: .mappedIfSafe) else { return false }
    return SHA256.hash(data: data).map { String(format:"%02x",$0) }.joined() == sha
  }
  static func download(_ url: String, to file: URL, sha: String) async throws {
    let dir = file.deletingLastPathComponent()
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
    let (temp, response) = try await URLSession.shared.download(from: URL(string:url)!)
    defer { try? FileManager.default.removeItem(at: temp) }
    guard (response as? HTTPURLResponse)?.statusCode == 200,
      await valid(temp, sha: sha) else { throw URLError(.cannotDecodeContentData) }
    try Task.checkCancellation()
    if FileManager.default.fileExists(atPath:file.path) {
      _ = try FileManager.default.replaceItemAt(file, withItemAt: temp)
    } else {
      try FileManager.default.moveItem(at:temp, to:file)
    }
  }
  static func installOllama() async throws -> URL {
    let archive = root.appendingPathComponent(UUID().uuidString + ".tgz")
    let dir = root.appendingPathComponent(UUID().uuidString)
    let fm = FileManager.default
    defer { try? fm.removeItem(at: archive); try? fm.removeItem(at: dir) }
    try await download("https://github.com/ollama/ollama/releases/download/v0.40.26/ollama-darwin.tgz",
      to: archive, sha: "9398294c675959cbe0e01aa87682dc01efd36a38d307eaa7ce1ba4bae040ab3c")
    try fm.createDirectory(at: dir, withIntermediateDirectories: true)
    let unpack = Process()
    unpack.executableURL = URL(fileURLWithPath:"/usr/bin/tar")
    unpack.arguments = ["-xzf",archive.path,"-C",dir.path]
    try unpack.run()
    unpack.waitUntilExit()
    guard unpack.terminationStatus == 0, fm.isExecutableFile(atPath: dir.appendingPathComponent("ollama").path)
    else { throw URLError(.cannotDecodeContentData) }
    try Task.checkCancellation()
    let destination = root.appendingPathComponent("Ollama")
    try fm.moveItem(at: dir, to: destination)
    return destination.appendingPathComponent("ollama")
  }
}

@MainActor final class ModelSetup: ObservableObject {
  static let speech = ModelSetup(true)
  static let text = ModelSetup(false)
  let speechProvider: Bool
  let defaults: UserDefaults
  let key: String
  @Published var choice: String
  @Published var message = ""
  @Published var working = false
  @Published var installed = [String]()
  private var job: Task<Void,Never>?
  private var server: Process?
  private let session: URLSession
  private let port: UInt16
  private let modelBase:String
  private let catalog:[WhisperWeights]
  init(_ speech: Bool, defaults: UserDefaults = .standard, port: UInt16 = 11434,
       modelBase:String="https://huggingface.co/ggerganov/whisper.cpp/resolve/main/",
       catalog:[WhisperWeights]=WhisperWeights.catalog) {
    self.modelBase=modelBase
    self.catalog=catalog
    self.port = port
    self.defaults = defaults
    speechProvider = speech
    key = speech ? "whisper" : "ollama"
    choice = defaults.string(forKey:key+"Choice") ?? (defaults.bool(forKey:key+"Enabled") ? "custom" : "")
    let config = URLSessionConfiguration.ephemeral
    config.connectionProxyDictionary = [:]
    session = URLSession(configuration:config, delegate:LocalOnly(), delegateQueue:nil)
  }
  func restore() {
    guard !choice.isEmpty, choice != "custom" else { return }
    defaults.set(false, forKey:key+"Enabled")
    select(choice, allowDownload:false)
  }
  @Published var failedChoice:String?
  func cancel() {
    job?.cancel()
    working=false
    message=""
    failedChoice=nil
    if defaults.bool(forKey:key+"Enabled") {
      choice = defaults.string(forKey:key+"Choice") ?? "custom"
    } else {
      choice = ""
      defaults.removeObject(forKey:key+"Choice")
    }
  }
  func select(_ name: String, allowDownload: Bool = true) {
    failedChoice=nil
    job?.cancel()
    choice = name
    if name.isEmpty || name == "custom" {
      defaults.set(name, forKey:key+"Choice")
      defaults.set(name == "custom", forKey:key+"Enabled")
    }
    working = false
    message = ""
    guard !name.isEmpty, name != "custom" else { return }
    working = true
    message = "Checking installed models…"
    job = Task {
      do {
        if speechProvider {
          guard let weights = catalog.first(where: { $0.name == name }) else {
            throw URLError(.unsupportedURL)
          }
          if !(await ModelFiles.valid(weights.file, sha: weights.sha)) {
            try Task.checkCancellation()
            guard allowDownload else { throw URLError(.fileDoesNotExist) }
            message = L("Downloading") + " Whisper · " + weights.size
            try await ModelFiles.download(modelBase + weights.filename,
              to:weights.file, sha:weights.sha)
          }
        } else {
          try await prepareOllama(name, allowDownload:allowDownload)
        }
        try Task.checkCancellation()
        defaults.set(name, forKey:key+"Choice")
        defaults.set(true, forKey:key+"Enabled")
        message = speechProvider ? "Ready · Transcribes when you stop." : "Ready · Punctuates locally."
      } catch {
        guard !Task.isCancelled else { return }
        cancel()
        failedChoice=name
        if allowDownload {
          message = localizedFailure(error.localizedDescription, fallback:"Model setup failed. Check the connection and available disk space.")
        } else {
          choice = ""
          message = "Model unavailable. Using built-in models. Retry to download."
        }
      }
      working = false
    }
  }
  private func request(_ path: String) -> URLRequest {
    URLRequest(url:URL(string:"http://127.0.0.1:\(port)/api/" + path)!,timeoutInterval:3)
  }
  func discover() async throws {
    let (data,reply) = try await session.data(for:request("tags"))
    guard (reply as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    installed = try ModelDiscovery.parse(data, speech:false)
  }
  private func prepareOllama(_ name: String, allowDownload: Bool) async throws {
    do { try await discover() } catch {
      try Task.checkCancellation()
      guard port == 11434 else { throw error }
      if server?.isRunning != true {
        let paths = ["/Applications/Ollama.app/Contents/Resources/ollama","/opt/homebrew/bin/ollama",
          "/usr/local/bin/ollama",ModelFiles.root.appendingPathComponent("Ollama/ollama").path]
        let executable: URL
        if let path = paths.first(where: FileManager.default.isExecutableFile(atPath:)) {
          executable = URL(fileURLWithPath:path)
        } else {
          guard allowDownload else { throw URLError(.fileDoesNotExist) }
          message = "Downloading Ollama · 199 MB"
          executable = try await ModelFiles.installOllama()
        }
        try Task.checkCancellation()
        message = "Starting Ollama…"
        let process = Process()
        process.executableURL = executable
        process.arguments = ["serve"]
        var env = ProcessInfo.processInfo.environment
        env["OLLAMA_HOST"] = "127.0.0.1:11434"
        env["OLLAMA_NO_CLOUD"] = "1"
        process.environment = env
        try process.run()
        server = process
      }
      for _ in 0..<40 {
        try await Task.sleep(for:.milliseconds(300))
        if (try? await discover()) != nil { break }
      }
      try await discover()
    }
    try Task.checkCancellation()
    if installed.contains(name) { return }
    guard allowDownload, Self.models.contains(name) else { throw URLError(.fileDoesNotExist) }
    message = L("Downloading") + " " + name + "…"
    var pull = request("pull")
    pull.httpMethod = "POST"
    pull.timeoutInterval = 180
    pull.setValue("application/json",forHTTPHeaderField:"Content-Type")
    pull.httpBody = try JSONSerialization.data(withJSONObject:["model":name,"stream":true])
    let (bytes,response) = try await session.bytes(for:pull)
    guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
    for try await line in bytes.lines {
      try Task.checkCancellation()
      guard let row = try JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String:Any] else { continue }
      if let error = row["error"] as? String {
        throw NSError(domain:"Ollama",code:1,userInfo:[NSLocalizedDescriptionKey:error])
      }
      if let total = row["total"] as? Double, total > 0, let done = row["completed"] as? Double {
        message = L("Downloading") + " \(name) · \(Int(100 * done / total))%"
      }
    }
    try await discover()
    guard installed.contains(name) else { throw URLError(.cannotLoadFromNetwork) }
  }
  static let models = ["qwen3:0.6b","qwen3:1.7b","qwen3:4b"]
  func stop() { job?.cancel(); if server?.isRunning == true { server?.terminate() } }
}
