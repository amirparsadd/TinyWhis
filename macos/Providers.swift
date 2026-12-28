import SwiftUI

struct ModelSettings {
  let whisper: Bool
  let ollama: Bool
  let environment: [String: String]

  init(_ defaults: UserDefaults = .standard) {
    whisper = defaults.bool(forKey: "whisperEnabled")
    ollama = defaults.bool(forKey: "ollamaEnabled")
    var values = [String:String]()
    for (name, value) in [("WHISPER_MODEL","whisper-1"), ("WHISPER_PORT","8080"),
                          ("OLLAMA_MODEL","qwen3:0.6b"), ("OLLAMA_PORT","11434")] {
      values["TINYWHIS_" + name] = defaults.string(forKey: name) ?? value
    }
    if whisper, let name = defaults.string(forKey:"whisperChoice"),
      let weights = WhisperWeights.catalog.first(where: { $0.name == name }) {
      values["TINYWHIS_WHISPER_FILE"] = weights.file.path
      values["TINYWHIS_WHISPER_MODEL"] = name
      values["TINYWHIS_WHISPER_PORT"] = "8080"
    }
    if ollama, let name = defaults.string(forKey:"ollamaChoice"), !name.isEmpty, name != "custom" {
      values["TINYWHIS_OLLAMA_MODEL"] = name
      values["TINYWHIS_OLLAMA_PORT"] = "11434"
    }
    environment = values
  }

  func arguments(terminal: Bool) throws -> [String] {
    var args = [String]()
    for (key, enabled) in [("WHISPER",whisper), ("OLLAMA",ollama && !terminal)] where enabled {
      let model = environment["TINYWHIS_" + key + "_MODEL"] ?? ""
      guard let port = UInt16(environment["TINYWHIS_" + key + "_PORT"] ?? ""), port > 0,
        !model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        model.utf8.count <= 200, model.rangeOfCharacter(from: .controlCharacters) == nil
      else { throw NSError(domain: "Provider", code: 1, userInfo: [
        NSLocalizedDescriptionKey: "Check the model name and port in Settings → Model providers."]) }
      args.append("--local-" + key.lowercased())
    }
    return args
  }
}

struct ProviderSettings: View {
  @ObservedObject var speech = ModelSetup.speech
  @ObservedObject var text = ModelSetup.text
  @AppStorage("WHISPER_MODEL") var speechModel = "whisper-1"
  @AppStorage("WHISPER_PORT") var speechPort = "8080"
  @AppStorage("OLLAMA_MODEL") var textModel = "qwen3:0.6b"
  @AppStorage("OLLAMA_PORT") var textPort = "11434"

  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      Text("Model providers").font(.headline)
      VStack(spacing: 0) {
        row(speech, "Speech recognition", icon:"waveform", standard:"TinyASR", alternative:"Whisper")
        if speech.choice == "custom" {
          fields($speechModel, $speechPort, speech:true, "Use a Whisper-compatible server on this Mac.")
        }
        Divider().padding(.horizontal, 16)
        Text("Optional Ollama runtime up to 199 MB plus model. Qwen3 0.6B totals up to 722 MB. Allow 2 GB of disk space. Choose Built-in to skip.").font(.callout).foregroundStyle(.secondary).padding(.horizontal)
        row(text, "Text formatting", icon:"textformat", standard:"Built-in", alternative:"Ollama")
        if text.choice.isEmpty {
          HStack {
            Text("Recommended for local formatting").foregroundStyle(.secondary)
            Spacer()
            Button(text.installed.contains("qwen3:0.6b") ? "Use Qwen3 0.6B" : "Get Qwen3 · 523 MB") {
              text.select("qwen3:0.6b")
            }
          }.font(.callout).padding(.horizontal,16).padding(.bottom,12)
        }
        if text.choice == "custom" {
          fields($textModel, $textPort, speech:false, "Use a custom local Ollama server.")
        }
      }.surface()
      HStack {
        Text("Choosing a model downloads it if needed.").font(.callout).foregroundStyle(.secondary)
        Spacer()
        if !speech.choice.isEmpty || !text.choice.isEmpty {
          Button("Use built-in models") { speech.select(""); text.select("") }
        }
      }
    }.task { try? await text.discover() }
  }

  func row(_ setup: ModelSetup, _ title: String, icon: String, standard: String, alternative: String) -> some View {
    VStack(alignment:.leading, spacing:8) {
      HStack {
        Image(systemName:icon).foregroundStyle(ice).frame(width:20)
        Text(LocalizedStringKey(title))
        Spacer()
        Picker(L(title), selection:Binding(get:{ setup.choice },set:{ setup.select($0) })) {
          Text(LocalizedStringKey(standard)).tag("")
          if setup.speechProvider {
            ForEach(WhisperWeights.catalog, id: \.name) { item in
              Text("Whisper " + item.name + " · " + item.size).tag(item.name)
            }
          } else {
            ForEach(ModelSetup.models + setup.installed.filter { !ModelSetup.models.contains($0) },id: \.self) { name in
              Text("Ollama · " + name + (setup.installed.contains(name) ? " ✓" : "")).tag(name)
            }
          }
          Divider()
          Text(String(format:L("Custom %@ server…"),alternative)).tag("custom")
        }.labelsHidden().accessibilityLabel(Text(LocalizedStringKey(title))).frame(width:246)
      }
      if !setup.message.isEmpty {
        HStack {
          if setup.working { ProgressView().controlSize(.small) }
          Text(L(setup.message)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
          Spacer()
          if setup.working {
            Button("Cancel") { setup.cancel() }
          } else if let failed = setup.failedChoice {
            Button("Retry") { setup.select(failed) }
          }
        }
      }
    }.padding(.horizontal,16).padding(.vertical,14)
  }

  func fields(_ model: Binding<String>, _ port: Binding<String>, speech: Bool, _ help: String) -> some View {
    VStack(alignment: .leading, spacing: 8) {
      HStack {
        Text("Model")
        TextField("Model ID", text: model)
        Text("Port")
        TextField("Port", text: port).frame(width: 72)
      }.textFieldStyle(.roundedBorder)
      if (UInt16(port.wrappedValue) ?? 0) == 0 || model.wrappedValue.trimmingCharacters(in: .whitespaces).isEmpty {
        Text("Enter a model ID and a port from 1 to 65535.").foregroundStyle(.orange)
      }
      ModelDiscovery(speech: speech, port: port.wrappedValue, model: model).id(port.wrappedValue)
      Text(L(help)).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
    }.padding(.horizontal, 16).padding(.bottom, 14)
  }
}

final class LocalOnly: NSObject, URLSessionTaskDelegate {
  func urlSession(_ session: URLSession, task: URLSessionTask,
    willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
    completionHandler: @escaping @Sendable (URLRequest?) -> Void) {
    completionHandler(nil)
  }
}

struct ModelDiscovery: View {
  let speech: Bool
  let port: String
  @Binding var model: String
  @State private var names = [String]()
  @State private var result = ""
  @State private var checking = false

  static func parse(_ data: Data, speech: Bool) throws -> [String] {
    let root = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    guard let items = root?[speech ? "data" : "models"] as? [[String: Any]] else {
      throw URLError(.cannotParseResponse)
    }
    return Set(items.compactMap { item -> String? in
      if speech { return item["id"] as? String }
      guard item["remote_host"] == nil, item["remote_model"] == nil,
        let name = item["name"] as? String else { return nil }
      let lower = name.lowercased()
      return lower.hasSuffix(":cloud") || lower.hasSuffix("-cloud") ? nil : name
    }).sorted()
  }

  var body: some View {
    VStack(alignment: .leading, spacing: 6) {
      HStack {
        Button(checking ? "Checking…" : "Check server") {
          checking = true
          Task { await refresh() }
        }.disabled(checking || (UInt16(port) ?? 0) == 0)
        if !names.isEmpty {
          Menu("Choose model") {
            ForEach(names, id: \.self) { name in Button(name) { model = name } }
          }.frame(maxWidth: 170)
        }
      }
      if !result.isEmpty {
        Text(L(result)).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }
    }
  }

  @MainActor private func refresh() async {
    defer { checking = false }
    guard let number = UInt16(port), number > 0 else { return }
    let path = speech ? "/v1/models" : "/api/tags"
    let config = URLSessionConfiguration.ephemeral
    config.connectionProxyDictionary = [:]
    config.timeoutIntervalForRequest = 4
    let session = URLSession(configuration: config, delegate: LocalOnly(), delegateQueue: nil)
    defer { session.invalidateAndCancel() }
    names = []
    do {
      let (data, reply) = try await session.data(from: URL(string: "http://127.0.0.1:\(number)\(path)")!)
      guard let response = reply as? HTTPURLResponse, response.statusCode == 200,
        let models = try? Self.parse(data, speech: speech) else {
        result = "Server reached. Model list unavailable. Enter the model ID manually."
        return
      }
      names = models
      result = models.isEmpty ? "Server reached. No models listed." : "Server reached. Choose a listed model or enter its ID."
    } catch { result = "Couldn’t reach the local server. Check the port and try again." }
  }
}
