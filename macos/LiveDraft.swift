import AppKit

// Own only the text added at a collapsed caret during this recording.
final class LiveDraft {
  let field: Target
  let start: Int
  let initialCount: Int
  private let context: InsertionContext?
  private var written = ""
  private var lastAttempt: String?
  private var pending = false
  private var interrupted = false
  private var queuedPreview: String?
  private var onIdle: (() -> Void)?

  init?(_ field: Target) {
    guard !field.secure, let range = field.range, range.length == 0,
      let count = field.count, range.location <= count else { return nil }
    var settable = DarwinBoolean(false)
    guard AXUIElementIsAttributeSettable(field.element, kAXSelectedTextRangeAttribute as CFString,
      &settable) == .success, settable.boolValue else { return nil }
    self.field = field
    context = field.neighbors()
    start = range.location
    initialCount = count
  }

  private func select(_ range: NSRange) -> Bool {
    var r = CFRange(location: range.location, length: range.length)
    guard field.isCurrent, let value = AXValueCreate(.cfRange, &r) else { return false }
    return AXUIElementSetAttributeValue(field.element, kAXSelectedTextRangeAttribute as CFString,
      value) == .success && Target.selection(field.element) == range
  }

  private func matches() -> Bool {
    let n = written.utf16.count
    guard field.isCurrent, field.count == initialCount + n,
      Target.selection(field.element) == NSRange(location: start + n, length: 0) else { return false }
    if n == 0 { return true }
    let range = NSRange(location: start, length: n)
    if let current = field.string(range) { return current == written }
    guard let value = attribute(field.element, kAXValueAttribute) as? NSString,
      NSMaxRange(range) <= value.length else { return false }
    return value.substring(with: range) == written
  }

  private func replacement() -> Target? {
    guard !interrupted, matches() else { return nil }
    let range = NSRange(location: start, length: written.utf16.count)
    if range.length > 0 && !select(range) { return nil }
    return Target(element: field.element, range: range, secure: false)
  }

  // Replace only the changed tail. Starting from a Character boundary avoids
  // splitting a surrogate pair when converting the selection to AX UTF-16 offsets.
  private func change(to text: String) -> (Target, String)? {
    guard !interrupted, matches(), !text.isEmpty else { return nil }
    var prefix = ""
    for (old, new) in zip(written, text) {
      guard String(old).utf8.elementsEqual(String(new).utf8) else { break }
      prefix.append(old)
    }
    if prefix == text { prefix.removeLast() }
    let skip = prefix.utf16.count
    let range = NSRange(location: start + skip, length: written.utf16.count - skip)
    if range.length > 0 && !select(range) { return nil }
    let target = Target(element: field.element, range: range, secure: false)
    return (target, String(text.dropFirst(prefix.count)))
  }

  func preview(_ input: String, app: App) {
    guard !interrupted, !input.isEmpty else { return }
    if pending { queuedPreview = input; return }
    let text = app.formattedInsertion(input,context:context)
    guard text != written else { return }
    guard let (destination, edit) = change(to: text) else {
      interrupted = true
      app.showingDraft = false
      return
    }
    lastAttempt = text
    pending = true
    app.deliver(edit, to: destination, preview: true) { ok in
      self.pending = false
      if ok { self.written = text }
      self.interrupted = !ok || !self.matches()
      if app.draft === self { app.showingDraft = !self.interrupted }
      let next = self.onIdle
      self.onIdle = nil
      let latest = self.queuedPreview
      self.queuedPreview = nil
      if let next { next() }
      else if let latest, app.draft === self, app.listening {
        self.preview(latest, app: app)
      }
    }
  }

  func commit(_ input: String, app: App, completion: @escaping (Bool) -> Void) {
    if pending {
      onIdle = { self.commit(input, app: app, completion: completion) }
      return
    }
    guard !interrupted, matches() else {
      // A paste may settle after the AX timeout, or the caret may have moved.
      // Only read back the attempted draft here. Never edit a changed selection.
      let text = app.formattedInsertion(input, context: context)
      let range = NSRange(location: start, length: text.utf16.count)
      completion(lastAttempt == text && field.isCurrent &&
        field.count == initialCount + range.length && field.string(range) == text)
      return
    }
    let current = field.neighbors(replacing:written.utf16.count)
    let text = app.formattedInsertion(input,context:current == context ? context : nil)
    if text == written {
      app.observeInsertion(text, in: field, previous: initialCount)
      completion(true)
      return
    }
    guard let (destination, edit) = change(to: text) else { completion(false); return }
    app.deliver(edit, to: destination, preview: true) { ok in
      if ok { app.observeInsertion(text, in: self.field, previous: self.initialCount) }
      completion(ok)
    }
  }

  func discard(app: App, completion: @escaping (Bool)->Void = { _ in }) {
    if pending { onIdle = { self.discard(app: app,completion:completion) }; return }
    if written.isEmpty { completion(!interrupted); return }
    guard let target = replacement(), target.isCurrent,
      Target.selection(field.element) == target.range else { completion(false); return }
    if !target.usesWebInput && AXUIElementSetAttributeValue(field.element,
      kAXSelectedTextAttribute as CFString, "" as CFString) == .success { completion(field.count==initialCount); return }
    var pid: pid_t = 0
    guard AXUIElementGetPid(field.element, &pid) == .success, target.isCurrent,
      Target.selection(field.element) == target.range,
      let down = CGEvent(keyboardEventSource: nil, virtualKey: 51, keyDown: true),
      let up = CGEvent(keyboardEventSource: nil, virtualKey: 51, keyDown: false) else { completion(false); return }
    down.flags = []
    up.flags = []
    down.postToPid(pid)
    up.postToPid(pid)
    DispatchQueue.main.asyncAfter(deadline:.now()+0.2) {completion(self.field.count==self.initialCount)}
  }
}
