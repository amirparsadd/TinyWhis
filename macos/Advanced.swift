import NaturalLanguage
import SwiftUI

struct Totals: Codable {
  var words = 0, sessions = 0, inserted = 0
  var seconds = 0.0
  mutating func add(_ other: Self) {
    words += other.words
    sessions += other.sessions
    inserted += other.inserted
    seconds += other.seconds
  }
}
final class Usage: ObservableObject {
  struct Ledger: Codable {
    var days = [String: [String: Totals]]()
    var lastModel: String?
  }
  @Published private(set) var ledger = Ledger()
  @Published var warning = ""
  let file: URL
  init(file: URL = dictionary.deletingLastPathComponent().appendingPathComponent("usage.json")) {
    self.file = file
    if FileManager.default.fileExists(atPath: file.path) {
      do { ledger = try JSONDecoder().decode(Ledger.self, from: Data(contentsOf: file)) } catch {
        warning = "Usage data could not be read. The original file is untouched."
      }
    }
  }
  var total: Totals {
    ledger.days.values.flatMap { $0.values }.reduce(into: Totals()) { $0.add($1) }
  }
  func record(_ data: [String: Any], inserted: Bool) {
    guard warning.isEmpty, let raw = data["raw"] as? String, !raw.isEmpty,
      let code = data["language"] as? String, let seconds = data["seconds"] as? Double
    else { return }
    let formatter = DateFormatter()
    formatter.locale = Locale(identifier: "en_US_POSIX")
    formatter.dateFormat = "yyyy-MM-dd"
    let key = formatter.string(from: Date())
    let tokenizer = NLTokenizer(unit: .word)
    tokenizer.string = raw
    let count = tokenizer.tokens(for: raw.startIndex..<raw.endIndex).count
    ledger.days[key, default: [:]][code, default: Totals()].add(
      Totals(words: count, sessions: 1, inserted: inserted ? 1 : 0, seconds: seconds))
    ledger.lastModel = data["model"] as? String
    do { try JSONEncoder().encode(ledger).write(to: file, options: .atomic) } catch {
      warning = "Unable to save usage totals."
    }
  }
}
final class Downloads: ObservableObject {
  let folder = dictionary.deletingLastPathComponent().appendingPathComponent("models")
  let bundled = resources.appendingPathComponent("models")
  var mapping = [String: String]()
  @Published var installed = Set<String>()
  @Published var pending = Set<String>()
  @Published var failure = ""
  private let queue = DispatchQueue(label: "tinywhis.languages", qos: .utility)
  init() {
    do {
      mapping = try JSONDecoder().decode(
        [String: String].self,
        from: Data(contentsOf: resources.appendingPathComponent("packs.json")))
      scan()
    } catch { failure = "Language catalog unavailable." }
  }
  func scan() {
    installed = Set(
      mapping.values.filter { file in
        [folder, bundled].contains {
          FileManager.default.fileExists(atPath: $0.appendingPathComponent(file).path)
        }
      })
  }
  func get(_ code: String) {
    guard let file = mapping[code], !installed.contains(file), pending.insert(file).inserted else {
      return
    }
    failure = ""
    let paths = ["--download", bundled.path, folder.path, code]
    queue.async {
      let task = Process()
      let err = Pipe()
      task.executableURL = worker
      task.arguments = paths
      task.standardError = err
      task.standardOutput = FileHandle.nullDevice
      var message = ""
      do {
        try task.run()
        task.waitUntilExit()
        if task.terminationStatus != 0 {
          message = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
        }
      } catch { message = error.localizedDescription }
      let outcome = message
      DispatchQueue.main.async {
        self.pending.remove(file)
        self.scan()
        if !outcome.isEmpty { self.failure = outcome }
      }
    }
  }
}
struct Languages: View {
  @Environment(\.locale) private var locale
  @Binding var selection: String
  @ObservedObject var store: Downloads
  @State private var query = ""
  func name(_ code: String) -> String {
    locale.localizedString(forIdentifier: code) ?? code
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 13) {
      Text(
        "Only installed languages are detected. Choose Download to add a pack. Some languages share a pack."
      ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      HStack {
        Text("Spoken language")
        Spacer()
        LanguagePicker(store: store, selection: $selection)
      }
      TextField("Find a language", text: $query).textFieldStyle(.roundedBorder).controlSize(.large)
      if !store.failure.isEmpty { Text(store.failure).foregroundStyle(.red) }
      let codes = store.mapping.keys.filter {
        query.isEmpty || name($0).localizedCaseInsensitiveContains(query)
          || $0.localizedCaseInsensitiveContains(query)
      }.sorted { name($0) < name($1) }
      if codes.isEmpty { Text("No matching languages").foregroundStyle(.secondary) }
      ScrollView {
        LazyVStack(spacing: 6) {
          ForEach(codes, id: \.self) { code in
            let file = store.mapping[code]!
            SettingRow {
              VStack(alignment: .leading, spacing: 3) {
                Text(name(code)).lineLimit(1)
                Text(code).font(.caption).foregroundStyle(.secondary)
              }
              Spacer()
              if store.installed.contains(file) {
                if selection == code {
                  Label("Selected", systemImage: "checkmark").foregroundStyle(ice)
                } else {
                  Button("Use") { selection = code }
                }
              } else if store.pending.contains(file) {
                ProgressView().controlSize(.small)
                Text("Pending").foregroundStyle(.secondary)
              } else {
                Button("Download") { store.get(code) }
              }
            }
          }
        }
      }
    }.onAppear { store.scan() }
  }
}
struct Advanced: View {
  @ObservedObject var usage: Usage
  @ObservedObject var downloads: Downloads
  @ObservedObject var app: App
  var body: some View {
    let t = usage.total
    ScrollView {
      VStack(alignment: .leading, spacing: 15) {
        HStack(spacing: 10) {
          stat("Words", t.words.formatted())
          stat("Dictations", t.sessions.formatted())
          stat("Audio", Duration.seconds(t.seconds).formatted(.time(pattern: .hourMinuteSecond)))
        }
        Text(
          "Totals on this Mac · " + String(usage.ledger.days.count)
            + (usage.ledger.days.count == 1 ? " active day" : " active days")
        )
        .foregroundStyle(.secondary)
        if !usage.warning.isEmpty { Text(usage.warning).foregroundStyle(.red) }
        VStack(spacing: 11) {
          line("Speech recognition", ModelSettings().whisper ? "Local Whisper" : "TinyASR · INT4")
          line("Last model", usage.ledger.lastModel ?? "No dictations yet")
          line(
            "Language detection",
            "TinyLID · " + String(downloads.installed.count)
              + (downloads.installed.count == 1 ? " pack installed" : " packs installed"))
          line("Speech detection", "Silero VAD")
          line("Punctuation", ModelSettings().ollama ? "Local Ollama" : "Built-in")
          line("Audio input", "16 kHz · mono")
        }.padding(16).surface()
        OptionalDownloads(app:app,store:downloads)
        Toggle("Suggest dictionary entries after edits", isOn: $app.learning).toggleStyle(.switch)
        Text(
          "After you correct a spelling, choose Add to Dictionary to remember it. Daily totals by language stay on this Mac. TinyWhis doesn’t keep recordings or transcripts."
        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.padding(.bottom, 8)
    }
  }
  func line(_ label: String, _ value: String) -> some View {
    HStack {
      Text(label).foregroundStyle(.secondary)
      Spacer()
      Text(value)
    }
  }
  func stat(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(label).foregroundStyle(.secondary)
      Text(value).font(.title2.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(
        0.7)
    }.frame(maxWidth: .infinity, alignment: .leading).padding(14).surface()
  }
}

struct LanguagePicker: View {
  @Environment(\.locale) private var locale
  @ObservedObject var store: Downloads
  @Binding var selection: String
  private var installedCodes: [String] {
    store.mapping.compactMap { store.installed.contains($0.value) ? $0.key : nil }.sorted {
      let a = locale.localizedString(forIdentifier: $0) ?? $0
      let b = locale.localizedString(forIdentifier: $1) ?? $1
      return a.compare(b, options: .caseInsensitive, locale: locale) == .orderedAscending
    }
  }
  var body: some View {
    Picker("Spoken language", selection: $selection) {
      Text("Automatic").tag("")
      ForEach(installedCodes, id: \.self) { code in
        Text(locale.localizedString(forIdentifier: code) ?? code).tag(code)
      }
    }.labelsHidden().frame(width: 162)
  }
}

private struct OptionalDownloads: View {
  @ObservedObject var app: App
  @ObservedObject var store: Downloads
  @ObservedObject var speech = ModelSetup.speech
  @State private var removing: URL?
  @State private var error = ""
  @State private var files = [URL]()
  func refresh() {
    let packs = Set(store.mapping.values).sorted().map { store.folder.appendingPathComponent($0) }
    files = (WhisperWeights.catalog.map(\.file) + packs).filter { FileManager.default.fileExists(atPath:$0.path) }
  }
  func locked(_ file: URL) -> Bool {
    app.busy || speech.working || store.mapping[app.language] == file.lastPathComponent ||
      WhisperWeights.catalog.contains { $0.file == file && $0.name == speech.choice }
  }
  var body: some View {
    VStack(alignment:.leading,spacing:10) {
      if !files.isEmpty { Text("Optional downloads").font(.headline) }
      ForEach(files,id:\.self) { file in
        HStack {
          Text(file.deletingPathExtension().lastPathComponent).lineLimit(1)
          Spacer()
          if let size = try? file.resourceValues(forKeys:[.fileSizeKey]).fileSize {
            Text(ByteCountFormatter.string(fromByteCount:Int64(size),countStyle:.file)).foregroundStyle(.secondary)
          }
          Button("Remove") { removing = file }.disabled(locked(file))
        }
      }
      if !error.isEmpty { Text(error).foregroundStyle(.red) }
    }.onAppear(perform:refresh)
      .alert("Remove this download?",isPresented:Binding(get:{removing != nil},set:{if !$0 {removing=nil}}),presenting:removing) { file in
        Button("Remove",role:.destructive) {
          guard !locked(file) else {return}
          do { try FileManager.default.removeItem(at:file); store.scan(); refresh() }
          catch { self.error = error.localizedDescription }
        }
        Button("Cancel",role:.cancel){}
      } message: { file in Text(file.lastPathComponent + " can be downloaded again. Shared languages will also become unavailable.") }
  }
}
