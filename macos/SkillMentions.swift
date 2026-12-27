import Foundation

// Only read installed directory names. A mention is plain text in the editor.
struct SkillMentions {
  let names: Set<String>

  static func installed() -> Self {
    var names = Set<String>()
    let home = FileManager.default.homeDirectoryForCurrentUser
    for root in [".codex/skills", ".agents/skills"] {
      let dir = home.appendingPathComponent(root)
      let list = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil,
        options: [.skipsHiddenFiles])) ?? []
      for item in list where FileManager.default.fileExists(atPath: item.appendingPathComponent("SKILL.md").path) {
        names.insert(item.lastPathComponent)
      }
    }
    return Self(names: names)
  }

  private func resolve(_ phrase: String) -> String? {
    let words = phrase.lowercased().split { $0 == " " || $0 == "-" || $0 == "." }
    let exact = words.joined(separator:"-")
    if names.contains(exact) { return exact }
    let joined = words.joined()
    let matches = names.filter { $0.replacingOccurrences(of:"-",with:"") == joined }
    if matches.count == 1 { return matches.first }
    // Frequent acoustic aliases are only considered after an explicit skill cue.
    let aliases = ["dslop","deeslop","theslop","deslub","dslub","yslub"]
    return names.contains("deslop") && aliases.contains(joined) ? "deslop" : nil
  }

  func expand(_ text: String) -> String {
    guard !names.isEmpty else { return text }
    let request = #/(?i)\b(?:run|use|invoke|apply|load) +(?:the +)?([a-z][a-z.-]*(?: +[a-z][a-z.-]*){0,4}?) +skill\b/#
    var result = text
    for match in text.matches(of:request).reversed() {
      if let name = resolve(String(match.1)) {
        result.replaceSubrange(match.1.startIndex..<match.1.endIndex,with:"$"+name)
      }
    }
    let pattern = #/(?i)(?:\bdollar +sign(?:ed)? *|\$ *)([a-z][a-z-]*(?: +(?!dollar\b)[a-z][a-z-]*){0,4})/#
    let source = result
    for match in source.matches(of:pattern).reversed() {
      let words = match.1.split(separator:" ")
      for count in (1...words.count).reversed() {
        guard let name = resolve(words.prefix(count).joined(separator:" ")) else {continue}
        result.replaceSubrange(match.range.lowerBound..<words[count-1].endIndex,with:"$"+name)
        break
      }
    }
    return result
  }
}
