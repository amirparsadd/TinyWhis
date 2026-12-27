import AppKit

enum Shortcut: String, CaseIterable {
  case fn = "Fn", option = "Right Option", control = "Right Control", command = "Right Command"
  case f13 = "F13", f14 = "F14", f15 = "F15", f16 = "F16", f17 = "F17", f18 = "F18", f19 = "F19"
  var key: (UInt16, NSEvent.ModifierFlags) {
    switch self {
    case .fn: (63, .function)
    case .option: (61, .option)
    case .control: (62, .control)
    case .command: (54, .command)
    case .f13: (105, [])
    case .f14: (107, [])
    case .f15: (113, [])
    case .f16: (106, [])
    case .f17: (64, [])
    case .f18: (79, [])
    case .f19: (80, [])
    }
  }
  func pressed(_ event: NSEvent) -> Bool? {
    guard event.keyCode == key.0 else { return nil }
    if key.1.isEmpty {
      guard event.type == .keyDown || event.type == .keyUp else { return nil }
      return event.type == .keyDown
    }
    guard event.type == .flagsChanged else { return nil }
    return event.modifierFlags.contains(key.1)
  }
}

enum Activation: String, CaseIterable {
  case automatic = "Tap or hold", toggle = "Tap to toggle", hold = "Hold to talk"

  func locks(after duration: TimeInterval) -> Bool {
    self == .toggle || (self == .automatic && duration < 0.35)
  }

  var help: String {
    switch self {
    case .automatic: "Tap for hands-free, or hold and release to finish."
    case .toggle: "Tap again to finish. Esc cancels."
    case .hold: "Release to insert. Tap Shift while holding for hands-free."
    }
  }
}
