import AppKit

final class SpeechPanel: NSPanel {
  override var canBecomeKey: Bool { false }
  override var canBecomeMain: Bool { false }
}

extension Target {
  static func terminalContext(bundle: String, description: String) -> Bool {
    switch bundle.lowercased() {
    case "com.apple.terminal", "com.googlecode.iterm2", "com.mitchellh.ghostty",
      "dev.warp.warp-stable", "org.alacritty", "net.kovidgoyal.kitty",
      "com.github.wez.wezterm", "co.zeit.hyper", "com.termius-dmg.mac":
      return true
    default:
      let label = description.lowercased()
      return ["ترمینال","پایانه","终端","ターミナル","терминал","terminal intégré","terminal integrado"].contains(where:label.contains) || label == "terminal" || label.contains("terminal input") || label.contains("terminal instance")
    }
  }

  var isTerminal: Bool {
    var pid: pid_t = 0
    guard AXUIElementGetPid(element, &pid) == .success else { return false }
    let bundle = NSRunningApplication(processIdentifier: pid)?.bundleIdentifier ?? ""
    let label = attribute(element, kAXDescriptionAttribute) as? String ?? ""
    return Self.terminalContext(bundle: bundle, description: label)
  }

  var count: Int? { (attribute(element, kAXNumberOfCharactersAttribute) as? NSNumber)?.intValue }
  func rangedValue(_ name: String, _ r: NSRange) -> CFTypeRef? {
    var range = CFRange(location: r.location, length: r.length)
    guard let param = AXValueCreate(.cfRange, &range) else { return nil }
    var value: CFTypeRef?
    guard
      AXUIElementCopyParameterizedAttributeValue(element, name as CFString, param, &value)
        == .success
    else { return nil }
    return value
  }
  func string(_ r: NSRange) -> String? {
    if let value = rangedValue(kAXStringForRangeParameterizedAttribute, r) as? String { return value }
    guard !secure, r.location >= 0, r.length >= 0,
      let value = attribute(element, kAXValueAttribute) as? NSString,
      r.location <= value.length, r.length <= value.length - r.location else { return nil }
    return value.substring(with: r)
  }
  var anchor: CGRect? {
    var rect = CGRect.zero
    if let range,
      let v = rangedValue(
        kAXBoundsForRangeParameterizedAttribute, NSRange(location: range.location, length: 0)),
      CFGetTypeID(v) == AXValueGetTypeID(), AXValueGetValue(v as! AXValue, .cgRect, &rect),
      rect.height > 0
    {
      return rect
    }
    var size = CGSize.zero
    var point = CGPoint.zero
    guard let pos = attribute(element, kAXPositionAttribute),
      let dims = attribute(element, kAXSizeAttribute),
      CFGetTypeID(pos) == AXValueGetTypeID(), CFGetTypeID(dims) == AXValueGetTypeID(),
      AXValueGetValue(pos as! AXValue, .cgPoint, &point),
      AXValueGetValue(dims as! AXValue, .cgSize, &size), size.height > 0
    else { return nil }
    return CGRect(origin: point, size: size)
  }
  var isCurrent: Bool {
    guard !secure, let now = Target.focused(), !now.secure, CFEqual(element, now.element) else {
      return false
    }
    var pid: pid_t = 0
    return AXUIElementGetPid(element, &pid) == .success
      && NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
  }
}
func overlayOrigin(anchor: CGRect?, screen: CGRect, size: CGSize) -> CGPoint {
  let x = (anchor?.midX ?? screen.midX) - size.width / 2
  var y = screen.minY + 24
  if let anchor {
    let above = anchor.maxY + 12
    if above + size.height <= screen.maxY - 8 {
      y = above
    } else if anchor.minY - 12 - size.height >= screen.minY + 8 {
      y = anchor.minY - 12 - size.height
    }
  }
  return CGPoint(x: max(screen.minX + 8, min(x, screen.maxX - size.width - 8)), y: y)
}
extension App {
  func presentOverlay(for field: Target?) {
    noticeTimer?.invalidate()
    let screens = NSScreen.screens
    guard let primary = screens.first else { return }
    let anchor = field?.anchor.map {
      CGRect(x: $0.minX, y: primary.frame.maxY - $0.maxY, width: $0.width, height: $0.height)
    }
    let point = anchor.map { CGPoint(x: $0.midX, y: $0.midY) } ?? NSEvent.mouseLocation
    let screen = screens.first { $0.frame.contains(point) } ?? NSScreen.main ?? primary
    panel.ignoresMouseEvents = !expanded
    panel.setContentSize(busy ? (expanded ? CGSize(width:480,height:280) : CGSize(width:overlaySize.width,height:overlaySize.height+20)) : CGSize(width: 292, height: 84))
    panel.setFrameOrigin(
      overlayOrigin(anchor: anchor, screen: screen.visibleFrame, size: panel.frame.size))
    panel.orderFrontRegardless()
  }
  func notice(_ message: String) {
    dismissSuggestion()
    status = L(message)
    snippet = ""
    presentOverlay(for: target)
    noticeTimer = Timer.scheduledTimer(withTimeInterval: 3.5, repeats: false) { [weak self] _ in
      guard let self, !self.busy else { return }
      self.panel.orderOut(nil)
    }
  }
}
