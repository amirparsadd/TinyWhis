import AppKit

extension App {
  func loadLibrary() {
    libraryErrors.removeAll()
    do {
      if !FileManager.default.fileExists(atPath: dictionary.path) { try saveWords("") }
      let lines = try String(contentsOf: dictionary, encoding: .utf8)
      try validateWords(dictionary)
      entries = lines.split(whereSeparator: { $0.isNewline }).map { line in
        let parts = line.components(separatedBy: "|").map {
          $0.trimmingCharacters(in: .whitespaces)
        }
        return Entry(name: parts[0], content: parts.dropFirst().joined(separator: "\n"))
      }
    } catch { libraryErrors[false] = error.localizedDescription }
    do {
      snippets = []
      if FileManager.default.fileExists(atPath: snippetsURL.path) {
        let saved = try JSONDecoder().decode(
          [String: String].self, from: Data(contentsOf: snippetsURL))
        snippets = saved.map { Entry(name: $0.key, content: $0.value) }.sorted { $0.name < $1.name }
      }
    } catch {
      libraryErrors[true] = error.localizedDescription
    }
  }
  func update(_ entry: Entry, snippet: Bool, remove: Bool) throws {
    func problem(_ msg: String) -> NSError {
      NSError(domain: "Library", code: 1, userInfo: [NSLocalizedDescriptionKey: msg])
    }
    if let problemText = libraryErrors[snippet] { throw problem(problemText) }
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
    try persist(list, snippet)
  }
  func persist(_ list:[Entry],_ snippet:Bool) throws {
    let url = snippet ? snippetsURL : dictionary
    if FileManager.default.fileExists(atPath:url.path) {
      try Data(contentsOf:url).write(to:url.appendingPathExtension("bak"),options:.atomic)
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
