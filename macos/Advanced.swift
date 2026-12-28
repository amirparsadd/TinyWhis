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
  func clear() {
    do {
      if FileManager.default.fileExists(atPath:file.path) { try FileManager.default.removeItem(at:file) }
      ledger=Ledger()
      warning=""
    } catch { warning=localizedFailure(error.localizedDescription, fallback:"Unable to clear usage totals.") }
  }
  var total: Totals {
    ledger.days.values.flatMap { $0.values }.reduce(into: Totals()) { $0.add($1) }
  }
  func record(_ data: [String: Any], inserted: Bool) {
    guard !UserDefaults.standard.bool(forKey:"disableUsage"), warning.isEmpty, let raw = data["raw"] as? String, !raw.isEmpty,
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
#if !MINI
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
  @Published var damaged=Set<String>()
  @Published var progress=[String:String]()
  private var tasks=[String:Process]()
  private var generation=0
  func names(_ file:String)->String {
    mapping.filter {$0.value==file}.keys.map {interfaceLanguage.localizedString(forIdentifier:$0) ?? $0}.sorted().joined(separator:", ")
  }
  func scan() {
    generation += 1
    let token=generation
    let files=Set(mapping.values)
    let builtIn=files.filter {FileManager.default.fileExists(atPath:bundled.appendingPathComponent($0).path)}
    installed.formUnion(builtIn)
    let local=files.subtracting(builtIn).filter {FileManager.default.fileExists(atPath:folder.appendingPathComponent($0).path)}
    installed.formIntersection(local.union(builtIn))
    queue.async {
      let valid=local.filter { file in
        let p=Process()
        p.executableURL=worker
        p.arguments=["--verify-pack",self.folder.path,file]
        p.standardOutput=FileHandle.nullDevice
        do {try p.run();p.waitUntilExit();return p.terminationStatus==0}
        catch {return false}
      }
      DispatchQueue.main.async {
        guard token == self.generation else {return}
        self.installed=builtIn.union(valid)
        self.damaged=local.subtracting(valid)
      }
    }
  }
  func cancel(_ file:String) {
    if let task=tasks.removeValue(forKey:file),task.isRunning {task.terminate()}
    pending.remove(file)
    progress[file]=nil
  }
  func get(_ code:String) {
    guard let file=mapping[code], !installed.contains(file),pending.insert(file).inserted else {return}
    failure=""
    let task=Process()
    tasks[file]=task
    task.executableURL=worker
    task.arguments=["--download",bundled.path,folder.path,code]
    let output=Pipe()
    task.standardOutput=output
    task.standardError=output
    queue.async {
      let started=DispatchQueue.main.sync { () -> Bool in
        guard self.tasks[file] === task else {return false}
        do {try task.run(); self.progress[file]="0 MB"; return true}
        catch {self.cancel(file); self.failure=localizedFailure(error.localizedDescription, fallback:"Download failed. Retry.");return false}
      }
      guard started else {return}
      var buffer=Data()
      while true {
        let data=output.fileHandleForReading.availableData
        if data.isEmpty {break}
        buffer.append(data)
        while let end=buffer.firstIndex(of:10) {
          if let row=try? JSONSerialization.jsonObject(with:buffer[..<end]) as? [String:Int],
             let received=row["received"],let total=row["total"] {
            DispatchQueue.main.async {
              if self.tasks[file] === task {self.progress[file]=String(format:"%.1f / %.1f MB",Double(received)/1e6,Double(total)/1e6)}
            }
          }
          buffer.removeSubrange(...end)
        }
      }
      task.waitUntilExit()
      DispatchQueue.main.async {
        guard self.tasks[file] === task else {return}
        self.cancel(file)
        self.scan()
        if task.terminationStatus != 0 {self.failure=self.names(file)+" · "+L("Download failed. Retry.")}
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
      if !store.failure.isEmpty { Text(L(store.failure)).foregroundStyle(.red) }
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
                Text(store.names(file)).fixedSize(horizontal:false, vertical:true).font(.caption).foregroundStyle(.secondary)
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
                Text(store.progress[file] ?? L("Queued")).foregroundStyle(.secondary)
                Button("Cancel"){store.cancel(file)}
              } else {
                Button(store.damaged.contains(file) ? "Repair" : "Download") { store.get(code) }
              }
            }
          }
        }
      }
    }.onAppear { store.scan() }
  }
}
#endif
struct Advanced: View {
  @ObservedObject var usage: Usage
  @ObservedObject var downloads: Downloads
  @ObservedObject var app: App
  @AppStorage("disableUsage") var disableUsage=false
  @AppStorage("excludedApps") var excludedApps=""
  @State var clearing=false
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
          L("Active days on this Mac") + " · " + String(usage.ledger.days.count)
        )
        .foregroundStyle(.secondary)
        HStack {
          Toggle("Save usage totals",isOn:Binding(get:{!disableUsage},set:{disableUsage = !$0}))
          Spacer()
          Button("Clear usage") { clearing=true }.alert("Clear usage?",isPresented:$clearing) {
            Button("Clear",role:.destructive) {usage.clear()}
            Button("Cancel",role:.cancel){}
          }
        }
        if !usage.warning.isEmpty { Text(L(usage.warning)).foregroundStyle(.red) }
        VStack(spacing: 11) {
          #if MINI
          line("Speech recognition", "Apple Speech")
          #else
          line("Speech recognition", ModelSettings().whisper ? "Local Whisper" : "TinyASR · INT4")
          line("Last model", usage.ledger.lastModel ?? "No dictations yet")
          line(
            "Language detection",
            "TinyLID · " + L("Installed packs") + " " + String(downloads.installed.count))
          line("Speech detection", "Silero VAD")
          line("Punctuation", ModelSettings().ollama ? "Local Ollama" : "Built-in")
          #endif
          line("Audio input", "16 kHz · mono")
        }.padding(16).surface()
        #if !MINI
        OptionalDownloads(app:app,store:downloads)
        #endif
        Text("When enabled, edits after dictation appear privately in Dictionary until you quit.").foregroundStyle(.secondary)
        if app.learning {TextField("Excluded apps · comma-separated bundle IDs",text:$excludedApps)}
        Toggle("Suggest dictionary entries after edits", isOn: $app.learning).toggleStyle(.switch)
        Text(
          "After you correct a spelling, choose Add to Dictionary to remember it. Daily totals by language stay on this Mac. TinyWhis doesn’t keep recordings or transcripts."
        ).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      }.padding(.bottom, 8)
    }
  }
  func line(_ label: String, _ value: String) -> some View {
    HStack {
      Text(L(label)).foregroundStyle(.secondary)
      Spacer()
      Text(L(value))
    }
  }
  func stat(_ label: String, _ value: String) -> some View {
    VStack(alignment: .leading, spacing: 6) {
      Text(L(label)).foregroundStyle(.secondary)
      Text(L(value)).font(.title2.weight(.medium)).monospacedDigit().lineLimit(1).minimumScaleFactor(
        0.7)
    }.frame(maxWidth: .infinity, alignment: .leading).padding(14).surface()
  }
}

struct LanguagePicker: View {
  @Environment(\.locale) private var locale
  @ObservedObject var store: Downloads
  @Binding var selection: String
  private var installedCodes: [String] {
    #if MINI
    store.codes.sorted {
      (locale.localizedString(forIdentifier: $0) ?? $0) < (locale.localizedString(forIdentifier: $1) ?? $1)
    }
    #else
    store.mapping.compactMap { store.installed.contains($0.value) ? $0.key : nil }.sorted {
      let a = locale.localizedString(forIdentifier: $0) ?? $0
      let b = locale.localizedString(forIdentifier: $1) ?? $1
      return a.compare(b, options: .caseInsensitive, locale: locale) == .orderedAscending
    }
    #endif
  }
  var body: some View {
    Picker("Spoken language", selection: $selection) {
      #if !MINI
      Text("Automatic").tag("")
      #endif
      ForEach(installedCodes, id: \.self) { code in
        Text(locale.localizedString(forIdentifier: code) ?? code).tag(code)
      }
    }.labelsHidden().accessibilityLabel("Spoken language").frame(width: 162)
  }
}

#if !MINI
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
    app.busy || store.pending.contains(file.lastPathComponent) || speech.working || store.mapping[app.language] == file.lastPathComponent ||
      WhisperWeights.catalog.contains { $0.file == file && $0.name == speech.choice || ($0.file == file && $0.name == speech.defaults.string(forKey:"whisperChoice")) }
  }
  var body: some View {
    VStack(alignment:.leading,spacing:10) {
      if !files.isEmpty { Text("Optional downloads").font(.headline) }
      ForEach(files,id:\.self) { file in
        HStack {
          VStack(alignment:.leading) {
            Text(store.names(file.lastPathComponent).isEmpty ? file.deletingPathExtension().lastPathComponent : store.names(file.lastPathComponent))
            if locked(file) { Text("Switch models or languages and finish active downloads before removal.").font(.caption) }
          }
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
          catch { self.error = localizedFailure(error.localizedDescription, fallback:"Unable to remove the download. Check folder permissions.") }
        }
        Button("Cancel",role:.cancel){}
      } message: { file in Text(file.lastPathComponent + " · " + store.names(file.lastPathComponent)) }
  }
}

#endif
