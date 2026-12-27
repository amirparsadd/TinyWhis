import AppKit

struct Correction: Hashable {
  let from: String
  let to: String

  // Keep the surrounding text identical and require a small spelling edit.
  static func extract(_ before: String, _ after: String) -> Correction? {
    guard before != after, before.utf16.count <= 16384, after.utf16.count <= 16384 else { return nil }
    func parts(_ s: String) -> [String] {
      s.matches(of: #/[\p{L}\p{M}\u{200C}]+|[^\p{L}\p{M}\u{200C}]+/#).map { String($0.output) }
    }
    let a = parts(before)
    let b = parts(after)
    var i = 0
    var endA = a.count
    var endB = b.count
    while i < min(endA, endB), a[i] == b[i] { i += 1 }
    while endA > i, endB > i, a[endA - 1] == b[endB - 1] {
      endA -= 1
      endB -= 1
    }
    guard [1, 3].contains(endA - i), [1, 3].contains(endB - i) else { return nil }
    let old = a[i..<endA].joined()
    let new = b[i..<endB].joined()
    let acronym = (2...6).contains(new.count) && new.allSatisfy { $0.isUppercase }
    for term in [old, new] {
      guard ((acronym ? 1 : 3)...48).contains(term.count), term.first?.isLetter == true,
        term.last?.isLetter == true,
        term.allSatisfy({ $0.isLetter || $0 == " " || (acronym && $0 == ".") || $0 == "\u{200c}" })
      else { return nil }
    }
    guard i == 0 || a[i - 1].allSatisfy({ $0.isWhitespace || ",،(".contains($0) }),
      endA == a.count || a[endA].allSatisfy({ $0.isWhitespace || ".,،?!؟)".contains($0) })
    else { return nil }
    if acronym && old.count <= 16 && old.count >= 2 {
      return Correction(from: old, to: new)
    }
    let x = Array(old.lowercased().filter { !$0.isWhitespace })
    let y = Array(new.lowercased().filter { !$0.isWhitespace })
    var row = Array(0...y.count)
    for (j, c) in x.enumerated() {
      var next = [j + 1]
      for (k, d) in y.enumerated() {
        next.append(min(row[k] + (c == d ? 0 : 1), row[k + 1] + 1, next[k] + 1))
      }
      row = next
    }
    guard row[y.count] <= max(1, min(5, max(x.count, y.count) / 2)) else { return nil }
    return Correction(from: old, to: new)
  }
}
extension App {
  func ignoreCorrection(_ edit: Correction) {
    pendingCorrections.removeAll { $0 == edit }
    if suggestion == edit { dismissSuggestion() }
  }

  func dismissSuggestion() {
    guard suggestion != nil else { return }
    noticeTimer?.invalidate()
    suggestion = nil
    panel.ignoresMouseEvents = true
    panel.orderOut(nil)
  }

  func suggest(_ edit: Correction, in field: Target? = nil) {
    guard learning, !busy, !entries.contains(where: {
      $0.name.lowercased() == edit.from.lowercased()
        || $0.content.split(separator: "\n").contains { $0.lowercased() == edit.from.lowercased() }
    }) else { return }
    guard !pendingCorrections.contains(edit) else { return }
    if pendingCorrections.count >= 8 { pendingCorrections.removeFirst() }
    pendingCorrections.append(edit)
    suggestion = edit
    panel.ignoresMouseEvents = false
    presentOverlay(for: field)
    noticeTimer = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
      self?.dismissSuggestion()
    }
  }

  func acceptSuggestion(_ selected: Correction? = nil) {
    guard let edit = selected ?? suggestion, learning, !busy else { return }
    dismissSuggestion()
    var item = entries.first { $0.name == edit.to } ?? Entry(name: edit.to)
    guard
      !entries.contains(where: {
        $0.name.lowercased() == edit.from.lowercased()
          || $0.content.split(separator: "\n").contains(where: {
            $0.lowercased() == edit.from.lowercased()
          })
      })
    else { return }
    if edit.from.lowercased() != edit.to.lowercased() {
      item.content += (item.content.isEmpty ? "" : "\n") + edit.from
    }
    do {
      try update(item, snippet: false, remove: false)
      pendingCorrections.removeAll { $0.from.lowercased() == edit.from.lowercased() }
      notice("Spelling added to Dictionary")
    } catch { notice(error.localizedDescription) }
  }

  func observeInsertion(_ text: String, in field: Target, previous: Int?) {
    guard learning, let initial = field.range, let previous, text.utf16.count <= 16384,
      !snippets.contains(where: { $0.content == text })
    else { return }
    let start = initial.location
    let untouched = previous - initial.length
    // Both normal and live insertions have already been confirmed by the caller.
    var baseline = text
    var last = text
    var stable = 0
    let began = Date()
    observation = Timer.scheduledTimer(withTimeInterval: 0.35, repeats: true) { [weak self] timer in
      guard let self, self.learning, !self.busy, Date().timeIntervalSince(began) < 45,
        field.isCurrent, let count = field.count
      else {
        timer.invalidate()
        return
      }
      let length = count - untouched
      guard length >= 0, length <= text.utf16.count + 48, start + length <= count,
        let selection = Target.selection(field.element), selection.location >= start,
        NSMaxRange(selection) <= start + length,
        let current = field.string(NSRange(location: start, length: length))
      else {
        timer.invalidate()
        return
      }
      if current != last {
        last = current
        stable = 0
        return
      }
      stable += 1
      guard stable == 3, current != baseline else { return }
      defer { baseline = current }
      if let change = Correction.extract(baseline, current) {
        self.suggest(change, in: Target.focused())
      }
    }
  }
}
