import Foundation

extension App {
  func loadLibrary() {
    do {
      if !FileManager.default.fileExists(atPath: dictionary.path) { try saveWords("") }
      let lines = try String(contentsOf: dictionary, encoding: .utf8)
      entries = lines.split(whereSeparator: { $0.isNewline }).map { line in
        let parts = line.components(separatedBy: "|").map {
          $0.trimmingCharacters(in: .whitespaces)
        }
        return Entry(name: parts[0], content: parts.dropFirst().joined(separator: "\n"))
      }
      if !UserDefaults.standard.bool(forKey: "seedTinyWhis") {
        if !entries.contains(where: {
          $0.name.lowercased() == "tinywhis"
            || $0.content.lowercased().split(separator: "\n").contains("tinywhis")
        }) {
          try update(Entry(name: "TinyWhis"), snippet: false, remove: false)
        }
        UserDefaults.standard.set(true, forKey: "seedTinyWhis")
      }
      if !UserDefaults.standard.bool(forKey: "tinyWhisAliasesV1"),
        var item = entries.first(where: { $0.name == "TinyWhis" }) {
        let used = Set(entries.flatMap { [$0.name.lowercased()] + $0.content.lowercased().components(separatedBy: "\n") })
        let variants = ["Tiny vis", "Tinnivis", "Tiny wiz", "Tiny whiz", "Tiny wis", "Tiny whis", "Tinyvis", "Tiny biz"]
          .filter { !used.contains($0.lowercased()) }
        if !variants.isEmpty {
          item.content = ([item.content] + variants).filter { !$0.isEmpty }.joined(separator: "\n")
          try update(item, snippet: false, remove: false)
        }
        UserDefaults.standard.set(true, forKey: "tinyWhisAliasesV1")
      }
      if FileManager.default.fileExists(atPath: snippetsURL.path) {
        let saved = try JSONDecoder().decode(
          [String: String].self, from: Data(contentsOf: snippetsURL))
        snippets = saved.map { Entry(name: $0.key, content: $0.value) }.sorted { $0.name < $1.name }
      }
    } catch {
      libraryError = error.localizedDescription
      status = libraryError
    }
  }
  func update(_ entry: Entry, snippet: Bool, remove: Bool) throws {
    func problem(_ msg: String) -> NSError {
      NSError(domain: "Library", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
    }
    guard libraryError.isEmpty else { throw problem(libraryError) }
    var list = snippet ? snippets : entries
    list.removeAll { $0.id == entry.id }
    if !remove {
      let name = entry.name.trimmingCharacters(in: .whitespacesAndNewlines)
      func key(_ value: String) -> String {
        var result = value.lowercased()
        if snippet {
          while let last = result.last, ".!?؟。".contains(last) { result.removeLast() }
        }
        return result
      }
      guard !key(name).isEmpty, !name.contains("|"), !name.contains(where: { $0.isNewline }),
        !list.contains(where: { key($0.name) == key(name) })
      else { throw problem("Choose a unique name without line breaks or vertical bars.") }
      var content = entry.content
      if snippet {
        guard !content.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
          throw problem("Enter the text to insert.")
        }
      } else {
        guard !content.contains("|") else { throw problem("Separate spellings with line breaks.") }
        content = content.split(whereSeparator: { $0.isNewline }).map {
          $0.trimmingCharacters(in: .whitespaces)
        }.filter { !$0.isEmpty }.joined(separator: "\n")
      }
      list.append(Entry(name: name, content: content))

    }
    if snippet {
      let data = try JSONEncoder().encode(
        Dictionary(uniqueKeysWithValues: list.map { ($0.name, $0.content) }))
      try data.write(to: snippetsURL, options: .atomic)
      snippets = list
    } else {
      try saveWords(
        list.map {
          ([$0.name] + $0.content.split(separator: "\n").map(String.init)).joined(separator: " | ")
        }.joined(separator: "\n"))
      entries = list
    }
  }
}
