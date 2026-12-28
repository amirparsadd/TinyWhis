import AppKit

// Electron editors can accept AXSelectedText without dispatching a DOM input event.
// Use their normal paste handler and keep the original clipboard only in memory.
final class PasteLease {
  private let board: NSPasteboard
  private let saved: [NSPasteboardItem]
  private let revision: Int

  init?(_ text: String, board: NSPasteboard = .general) {
    self.board = board
    let original = board.changeCount
    var items = [NSPasteboardItem]()
    let sources=board.pasteboardItems ?? []
    guard sources.count<=16 else {return nil}
    var remaining=2*1024*1024
    for source in sources {
      let copy = NSPasteboardItem()
      for type in source.types {
        guard ![NSPasteboard.PasteboardType.tiff,.png,.pdf,.fileURL].contains(type), let data = source.data(forType: type),data.count<=remaining, copy.setData(data, forType: type) else { return nil }
        remaining-=data.count
      }
      items.append(copy)
    }
    guard board.changeCount == original else { return nil }
    saved = items
    let item = NSPasteboardItem()
    item.setString(text, forType: .string)
    item.setData(Data(), forType: .init("org.nspasteboard.TransientType"))
    board.clearContents()
    let written = board.writeObjects([item])
    revision = board.changeCount
    if !written { restore(); return nil }
  }

  func restore() {
    guard board.changeCount == revision else { return }
    board.clearContents()
    if !saved.isEmpty { board.writeObjects(saved) }
  }
}

extension Target {
  func neighbors(replacing length: Int? = nil) -> InsertionContext? {
    guard !secure, let range, let count, range.location >= 0,
      range.location <= count, !isTerminal, isCurrent else { return nil }
    let n = length ?? range.length
    guard n >= 0, n <= count - range.location else { return nil }
    let end = range.location + n
    func read(_ start: Int, _ size: Int) -> String? {
      if size == 0 { return "" }
      return rangedValue(kAXStringForRangeParameterizedAttribute,
        NSRange(location:start,length:size)) as? String
    }
    let size = min(64,range.location)
    guard let left = read(range.location-size,size), let right = read(end,min(64,count-end))
    else { return nil }
    return InsertionContext(left:left,right:right)
  }

  var isTextInput: Bool {
    guard !secure, let role = attribute(element, kAXRoleAttribute) as? String else { return false }
    return ["AXTextArea", "AXTextField", "AXComboBox"].contains(role)
      || attribute(element, "AXEditableAncestor") != nil
      || (attribute(element, "AXEditable") as? Bool) == true
  }

  var usesWebInput: Bool {
    var pid: pid_t = 0
    guard AXUIElementGetPid(element, &pid) == .success,
      let app = NSRunningApplication(processIdentifier: pid) else { return false }
    switch app.bundleIdentifier {
    case "com.google.Chrome", "com.apple.Safari", "org.mozilla.firefox", "com.microsoft.edgemac",
      "com.brave.Browser", "company.thebrowser.Browser", "com.vivaldi.Vivaldi":
      return true
    default: break
    }
    guard let url = app.bundleURL else { return false }
    return FileManager.default.fileExists(atPath: url.appendingPathComponent("Contents/Frameworks/Electron Framework.framework").path)
  }

  func paste(_ text: String) -> PasteLease? {
    guard isTextInput, !text.isEmpty,
      let down = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: true),
      let up = CGEvent(keyboardEventSource: nil, virtualKey: 9, keyDown: false),
      isCurrent, range == Target.selection(element),
      let lease = PasteLease(text) else { return nil }
    var pid: pid_t = 0
    guard AXUIElementGetPid(element, &pid) == .success, isCurrent, range == Target.selection(element)
    else { lease.restore(); return nil }
    down.flags = .maskCommand
    up.flags = .maskCommand
    down.postToPid(pid)
    up.postToPid(pid)
    return lease
  }

  func confirms(_ text: String, previous: Int?) -> Bool {
    guard isCurrent else { return false }
    guard let range else { return previous != nil && previous != count }
    let inserted = NSRange(location: range.location, length: text.utf16.count)
    if string(inserted) == text { return true }
    guard let after = Target.selection(element), after.length == 0,
      after.location == NSMaxRange(inserted), after != range else { return false }
    guard let previous, let count else { return true }
    return count == previous - range.length + inserted.length
  }
}

extension App {
  func formattedInsertion(_ input: String, context: InsertionContext?) -> String {
    guard let context, !snippets.contains(where: { $0.content == input }) else { return input }
    return context.adjusted(input)
  }

  func deliver(_ input: String, to field: Target, preview: Bool = false, completion: @escaping (Bool) -> Void) {
    guard !inserting, field.isCurrent, field.isTextInput || field.isTerminal else { completion(false); return }
    let terminal = field.isTerminal
    let text = preview || terminal || literal ? input : formattedInsertion(input,context:field.neighbors())
    if (terminal || literal) && (preview || text.contains(where: { $0.isNewline }) ||
      text.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) })) {
      completion(false)
      return
    }
    let previous = field.count
    let web = field.usesWebInput
    // Only fall back before posting a paste. A delayed paste must never be typed twice.
    if web, !UserDefaults.standard.bool(forKey: "noClipboard"), let lease = field.paste(text) {
      pendingPaste = lease
    } else if !field.insert(text, keyboardOnly: web) {
      completion(false)
      return
    }
    inserting = true
    observation?.invalidate()
    let deadline = ProcessInfo.processInfo.systemUptime + 0.85
    Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] timer in
      guard let self else { timer.invalidate(); return }
      let confirmed = field.confirms(text, previous: previous)
      guard confirmed || ProcessInfo.processInfo.systemUptime >= deadline else { return }
      timer.invalidate()
      self.pendingPaste?.restore()
      self.pendingPaste = nil
      self.inserting = false
      if confirmed && !preview && !terminal { self.observeInsertion(text, in: field, previous: previous) }
      completion(confirmed)
    }
  }
}
