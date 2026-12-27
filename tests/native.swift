import SwiftUI
import AVFoundation
let cocoa = NSApplication.shared
cocoa.setActivationPolicy(.prohibited)

// Test presentation requests without putting any windows on the user's desktop.
final class TestPanel: NSPanel {
  var presented = false
  override func orderFrontRegardless() { presented = true }
  override func orderOut(_ sender: Any?) { presented = false }
}
final class TestWindow: NSWindow {
  var simulatedVisibility = false
  override var isVisible: Bool { simulatedVisibility }
}
let suite = UUID().uuidString
let defaults = UserDefaults(suiteName: suite)!
defer {
  defaults.removePersistentDomain(forName: suite)
  try? FileManager.default.removeItem(at: sandbox)
}
let edit = Correction.extract("Send it to Nordwind.", "Send it to NordWind.")!
assert(edit == Correction(from: "Nordwind", to: "NordWind"))
assert(Correction.extract("Try north wind.", "Try Northwind.") != nil)
assert(Correction.extract("ممنون نیما.", "ممنون نیماز.") != nil)
assert(Correction.extract("Start at 3.", "Start at 4.") == nil)
assert(Correction.extract("Say yes.", "Say no.") == nil)
assert(Correction.extract("One.", "One. More words.") == nil)
assert(Correction.extract("x@mail.com", "x@mall.com") == nil)
let testApp = App()
testApp.learning=true
let testPanel = TestPanel(
  contentRect: .zero, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered,
  defer: false)
testApp.panel=testPanel
testApp.panel.ignoresMouseEvents=true

try saveWords("")
assert(Correction.extract("Use Visper Flow.", "Use Wispr Flow.") != nil)
assert(Correction.extract("Use Wisprflow.", "Use Wispr Flow.") != nil)
testApp.suggest(edit)
assert(testApp.suggestion == nil && testApp.pendingCorrections == [edit])
testApp.ignoreCorrection(edit)
assert(testApp.entries.isEmpty && testApp.panel.ignoresMouseEvents)
testApp.suggest(edit)
testApp.acceptSuggestion(testApp.pendingCorrections.last!)
assert(testApp.entries.first?.name == "NordWind")
assert(try! String(contentsOf: dictionary, encoding: .utf8) == "NordWind")
testApp.suggest(Correction(from: "Visper Flow", to: "Wispr Flow"))
testApp.acceptSuggestion(testApp.pendingCorrections.last!)
assert(testApp.entries.contains { $0.name == "Wispr Flow" && $0.content == "Visper Flow" })
let screen = CGRect(x: 0, y: 0, width: 900, height: 600)
let size = CGSize(width: 384, height: 142)
let above = overlayOrigin(
  anchor: CGRect(x: 820, y: 260, width: 1, height: 20), screen: screen, size: size)
let below = overlayOrigin(
  anchor: CGRect(x: 0, y: 560, width: 1, height: 25), screen: screen, size: size)
assert(above.y > 280 && above.x + 384 < 900 && below.y + 142 < 560 && below.x >= 0)
let file = sandbox.appendingPathComponent("usage.json")
let log = Usage(file: file)
log.record(
  ["raw": "Hello there", "language": "en", "seconds": 2.5, "model": "en-fa.tzf"], inserted: true)
let restored = Usage(file: file)
assert(restored.total.words == 2 && restored.total.sessions == 1 && restored.total.seconds == 2.5)
assert(!(try! String(contentsOf: file, encoding: .utf8)).contains("Hello"))
let p = SpeechPanel(
  contentRect: screen, styleMask: [.nonactivatingPanel, .borderless], backing: .buffered,
  defer: false)
assert(!p.canBecomeKey && !p.canBecomeMain)
print("Corrections, dictionary, placement, nonactivation and usage checks passed")

// No missing target, empty result or decoder error may open Settings.
let testWindow = TestWindow(
  contentRect: screen, styleMask: [.titled], backing: .buffered, defer: false)
testApp.window=testWindow
let dragIcon = AppDragIcon(frame: NSRect(x: 0, y: 0, width: 76, height: 76))
dragIcon.image = NSApp.applicationIconImage
let dragBoard = NSPasteboard.withUniqueName()
assert(dragBoard.writeObjects([dragIcon.dragItem().item as! NSPasteboardWriting]))
assert(NSURL(from: dragBoard) as URL? == Bundle.main.bundleURL)
dragBoard.releaseGlobally()
assert(!dragIcon.mouseDownCanMoveWindow)
assert(!testApp.accessPanel.hidesOnDeactivate)
assert(testApp.accessPanel.styleMask.contains(.nonactivatingPanel))
assert(testApp.accessPanel.level == .floating)
let statusMenu = testApp.statusMenu()
testApp.menuNeedsUpdate(statusMenu)
assert(statusMenu.items.first?.title == L("Show TinyWhis"))
assert(statusMenu.items.last?.action == #selector(NSApplication.terminate(_:)))
assert(statusMenu.items.last?.target === cocoa)
assert(!testApp.applicationShouldTerminateAfterLastWindowClosed(cocoa))
testWindow.simulatedVisibility=true
testApp.menuNeedsUpdate(statusMenu)
assert(statusMenu.items.first?.title == L("Hide TinyWhis"))
testWindow.simulatedVisibility=false
testApp.refreshAccess()
assert(testApp.trusted == AXIsProcessTrusted())
let front = NSWorkspace.shared.frontmostApplication?.processIdentifier
testApp.receive(["final": "Held for retry"])
assert(testApp.result == "Held for retry")
assert(!testApp.window.isVisible && testPanel.presented && !testPanel.isVisible)
testApp.receive(["error": "Device interrupted"])
testApp.receive(["final": ""])
assert(!testApp.window.isVisible && testPanel.presented && !testPanel.isVisible)
assert(NSWorkspace.shared.frontmostApplication?.processIdentifier == front)
testApp.panel.orderOut(nil)
testApp.result = ""
assert(testApp.downloads.mapping["fr"] == testApp.downloads.mapping["de"])
assert(testApp.downloads.installed.contains("en-fa.tzf"))
assert(testApp.downloads.mapping.count > 70)
print("Focus retention, retry and model catalog checks passed")

let history = WaveHistory()
history.append([0, 1, 0], at: 1)
let attack = history.level(at: 0.99)
assert(attack > 0 && attack < 1)
assert(abs(history.level(at: 0.985) - attack / 2) < 0.001)
assert(history.level(at: 1) < attack && history.level(at: 1) > 0)
history.reset()
assert(history.level(at: 1) == 0)
assert(OverlaySize.small.width < OverlaySize.medium.width)
assert(OverlaySize.medium.height < OverlaySize.large.height)

let board = NSPasteboard.withUniqueName()
defer { board.releaseGlobally() }
board.clearContents()
let originalItem = NSPasteboardItem()
originalItem.setString("original", forType: .string)
originalItem.setData(Data([1, 2]), forType: .init("org.tinywhis.test"))
assert(board.writeObjects([originalItem]))
let lease = PasteLease("hello سلام", board: board)!
assert(board.string(forType: .string) == "hello سلام")
lease.restore()
assert(board.string(forType: .string) == "original")
assert(board.data(forType: .init("org.tinywhis.test")) == Data([1, 2]))
let concurrent = PasteLease("temporary", board: board)!
board.clearContents()
board.setString("new copy", forType: .string)
concurrent.restore()
assert(board.string(forType: .string) == "new copy")
print("Waveform interpolation, overlay sizes and clipboard restoration passed")

let animated = WaveView(history)
animated.frame = NSRect(x: 0, y: 0, width: 180, height: 32)
let probe = SpeechPanel(contentRect: animated.frame, styleMask: [.nonactivatingPanel, .borderless],
  backing: .buffered, defer: false)
probe.contentView = animated
assert(!probe.isVisible)
func wavePixels() -> Data {
  let bitmap = animated.bitmapImageRepForCachingDisplay(in: animated.bounds)!
  animated.cacheDisplay(in: animated.bounds, to: bitmap)
  return bitmap.representation(using: .png, properties: [:])!
}
let flat = wavePixels()
history.append((0..<100).map { $0 % 25 < 8 ? 0.25 : 0 })
let voiced = wavePixels()
assert(flat != voiced)
RunLoop.main.run(until: Date().addingTimeInterval(0.08))
assert(wavePixels() != voiced)
assert(!probe.isVisible)
testApp.busy = true
testApp.listening = true
testApp.receive(["peaks": [0.2,0.3], "partial": "first words"])
assert(testApp.snippet == "first words")
testApp.receive(["partial": ""])
assert(testApp.snippet == "first words")
assert(Set(Shortcut.allCases.map { $0.key.0 }).count == Shortcut.allCases.count)
testApp.reset()
print("Rendered waveform moves and empty partials preserve the preview")

func trigger(_ down: Bool, at time: TimeInterval) -> NSEvent {
  let key = testApp.shortcut.key
  return NSEvent.keyEvent(with: key.1.isEmpty ? (down ? .keyDown : .keyUp) : .flagsChanged,
    location: .zero, modifierFlags: down ? key.1 : [], timestamp: time, windowNumber: 0,
    context: nil, characters: "", charactersIgnoringModifiers: "", isARepeat: false,
    keyCode: key.0)!
}
assert(Activation.automatic.locks(after: 0.2))
assert(!Activation.automatic.locks(after: 0.35))
assert(!Activation.hold.locks(after: 0.1))
assert(Activation.toggle.locks(after: 1.0))
for duration in [0.12, 0.8] {
  testApp.busy = true
  testApp.listening = true
  testApp.held = true
  testApp.pressedAt = 1
  testApp.key(trigger(false, at: 1 + duration))
  assert(testApp.listening == testApp.activation.locks(after: duration))
  assert(testApp.handsFree == testApp.listening)
  if testApp.handsFree {
    assert(testApp.stopHint.contains(testApp.shortcut.rawValue))
    testApp.key(trigger(true, at: 3))
    assert(!testApp.listening && !testApp.handsFree)
    testApp.key(trigger(false, at: 3.1))
    assert(!testApp.listening)
  }
  testApp.reset()
}
print("Tap, hold, hands-free hint and second press passed")

assert(Target.terminalContext(bundle: "com.apple.Terminal", description: ""))
assert(Target.terminalContext(bundle: "com.googlecode.iterm2", description: ""))
assert(Target.terminalContext(bundle: "com.microsoft.VSCode", description: "Terminal input"))
assert(!Target.terminalContext(bundle: "com.apple.TextEdit", description: "Document"))
print("Terminal context checks passed")

let yc = Correction.extract("Look at Why See startups.", "Look at YC startups.")!
assert(yc == Correction(from: "Why See", to: "YC"))
assert(Correction.extract("Use Y C.", "Use YC.") != nil)
assert(Correction.extract("Use yc.", "Use YC.") != nil)
testApp.suggest(yc)
testApp.dismissSuggestion()
assert(testApp.pendingCorrections == [yc])
testApp.acceptSuggestion(yc)
assert(testApp.entries.contains { $0.name == "YC" && $0.content == "Why See" })
assert(testApp.pendingCorrections.isEmpty)
let names = SkillMentions(names: ["deslop", "continue-thread"])
assert(names.expand("Use the dollar sign de slop skill.") == "Use the $deslop skill.")
assert(names.expand("Use dollar signedy slub skill.") == "Use dollar signedy slub skill.")
assert(names.expand("Dollar sign continue thread and dollar sign de slop.") == "$continue-thread and $deslop.")
assert(names.expand("It costs five dollars.") == "It costs five dollars.")
assert(names.expand("Dollar sign unknown.") == "Dollar sign unknown.")
assert(try! ModelSettings(defaults).arguments(terminal: false).isEmpty)
defaults.set(true, forKey: "whisperEnabled")
defaults.set(true, forKey: "ollamaEnabled")
assert(try! ModelSettings(defaults).arguments(terminal: false) == ["--local-whisper","--local-ollama"])
assert(try! ModelSettings(defaults).arguments(terminal: true) == ["--local-whisper"])
defaults.set("-1", forKey: "WHISPER_PORT")
assert((try? ModelSettings(defaults).arguments(terminal: false)) == nil)
assert(try! ModelDiscovery.parse(Data(#"{"models":[{"name":"tiny"}]}"#.utf8), speech: false) == ["tiny"])
assert(try! ModelDiscovery.parse(Data(#"{"data":[{"id":"demo"}]}"#.utf8), speech: true) == ["demo"])
var level = MicrophoneLeveler()
var samples = [Float](repeating: 0, count: 16000)
samples.withUnsafeMutableBufferPointer { level.process($0) }
assert(samples.allSatisfy { $0 == 0 })
samples = (0..<16000).map { 0.002 * sin(Float($0) * 0.25) }
samples.withUnsafeMutableBufferPointer { level.process($0) }
assert(samples.max()! > 0.04)
samples = [1,-1,1,-1,0,0]
samples.withUnsafeMutableBufferPointer { level.process($0) }
assert(samples.allSatisfy { abs($0) <= 1 })
print("Acronyms, review queue, T3 mentions, model configuration and soft speech passed")
assert(MicrophoneTest.summary([]).contains("No audio"))
assert(MicrophoneTest.summary([0, 0, 0]).contains("Silent"))
assert(MicrophoneTest.summary([Double](repeating: 0.001, count: 40) + [1]).contains("Very low"))
assert(MicrophoneTest.summary([0.05, 0.4]).contains("detected"))
print("Microphone diagnostics passed")
for (left,right,input,expected) in [
  ("Run.","","Next."," Next."), ("Done",".","today."," today"),
  ("Ask "," to review.","Alex.","Alex"), ("Hello","","دنیا"," دنیا"),
  ("Please "," tomorrow.","Send it.","send it"), ("A","B","and"," and "),
  ("می‌","","روم","روم"), ("("," )","draft","draft"), ("Copy ","","/tmp/x","/tmp/x")
] {
  assert(InsertionContext(left:left,right:right).adjusted(input) == expected)
}
print("Smart insertion, mixed scripts and literal paths passed")
for variant in ["DE slop", "D. E. slop", "deslop", "de-slop"] {
  assert(names.expand("Run the \(variant) skill.") == "Run the $deslop skill.")
}
assert(names.expand("D slop is connected.") == "D slop is connected.")
assert(names.expand("Use the $deslop skill.") == "Use the $deslop skill.")
assert(SkillMentions(names:[]).expand("Run the D slop skill.") == "Run the D slop skill.")

assert(names.expand("Apply the continue thread skill.") == "Apply the $continue-thread skill.")
assert(names.expand("Run the missing skill.") == "Run the missing skill.")

testApp.snippets = [Entry(name: "Weekly report", content: "One")]
do {
  try testApp.update(Entry(name: "weekly report?", content: "Two"), snippet: true, remove: false)
  assertionFailure("An ambiguous snippet was accepted")
} catch {
  assert(testApp.snippets.count == 1)
}
testApp.snippets = []
print("Snippet trigger collision rejected")

assert(names.expand("Run the D slop skill.") == "Run the D slop skill.")
try Data([0xff]).write(to:snippetsURL)
testApp.loadLibrary()
assert(testApp.libraryErrors[true] != nil && testApp.libraryErrors[false] == nil)
try testApp.update(Entry(name:"Independent"),snippet:false,remove:false)
assert(try! Data(contentsOf:snippetsURL) == Data([0xff]))
testApp.usage.clear()
assert(testApp.usage.total.words == 0)
print("Damaged library isolation and usage reset passed")
