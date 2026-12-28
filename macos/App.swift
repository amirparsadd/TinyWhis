import AVFoundation
import AppKit
import OSLog
import SwiftUI

let blue = Color(red: 0.22, green: 0.36, blue: 0.98)
func attribute(_ el: AXUIElement, _ name: String) -> CFTypeRef? {
  var v: CFTypeRef?
  guard AXUIElementCopyAttributeValue(el, name as CFString, &v) == .success else { return nil }
  return v
}
struct Target {
  let element: AXUIElement
  let range: NSRange?
  static func selection(_ el: AXUIElement) -> NSRange? {
    guard let value = attribute(el, kAXSelectedTextRangeAttribute),
      CFGetTypeID(value) == AXValueGetTypeID()
    else { return nil }
    var range = CFRange()
    guard AXValueGetValue(value as! AXValue, .cfRange, &range) else { return nil }
    return NSRange(location: range.location, length: range.length)
  }
  let secure: Bool
  static func focused() -> Target? {
    guard AXIsProcessTrusted(), let front = NSWorkspace.shared.frontmostApplication else {
      return nil
    }
    let app = AXUIElementCreateApplication(front.processIdentifier)
    AXUIElementSetMessagingTimeout(app, 0.2)
    func readFocus() -> CFTypeRef? {
      attribute(app, kAXFocusedUIElementAttribute)
        ?? attribute(AXUIElementCreateSystemWide(), kAXFocusedUIElementAttribute)
    }
    var focused = readFocus()
    // Some Chromium editors expose only the window until accessibility is enabled.
    if focused == nil
      || (focused.map {
        CFGetTypeID($0) == AXUIElementGetTypeID()
          && (attribute($0 as! AXUIElement, kAXRoleAttribute) as? String) == "AXWindow"
      } ?? false)
    {
      if AXUIElementSetAttributeValue(app, "AXManualAccessibility" as CFString, kCFBooleanTrue)
        == .success
      {
        focused = readFocus()
      }
    }
    guard let item = focused, CFGetTypeID(item) == AXUIElementGetTypeID() else { return nil }
    let el = item as! AXUIElement
    var pid: pid_t = 0
    guard AXUIElementGetPid(el, &pid) == .success, pid == front.processIdentifier else {
      return nil
    }
    return Target(
      element: el, range: selection(el),
      secure: (attribute(el, kAXSubroleAttribute) as? String) == "AXSecureTextField")
  }
  func insert(_ text: String) -> Bool {
    guard !secure, let now = Target.focused(), !now.secure, CFEqual(element, now.element),
      !text.isEmpty
    else { return false }
    guard range == now.range else { return false }
    var canSet = DarwinBoolean(false)
    if AXUIElementIsAttributeSettable(element, kAXSelectedTextAttribute as CFString, &canSet)
      == .success && canSet.boolValue
    {
      let code = AXUIElementSetAttributeValue(
        element, kAXSelectedTextAttribute as CFString, text as CFString)
      if code == .success { return true }
      if code != .attributeUnsupported && code != .notImplemented { return false }
    }
    guard let role = attribute(element, kAXRoleAttribute) as? String,
      ["AXTextField", "AXTextArea", "AXComboBox"].contains(role) || range != nil
    else { return false }
    var pid: pid_t = 0
    guard AXUIElementGetPid(element, &pid) == .success,
      NSWorkspace.shared.frontmostApplication?.processIdentifier == pid
    else { return false }
    var buffer = [UniChar]()
    func send() -> Bool {
      guard let down = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: true),
        let up = CGEvent(keyboardEventSource: nil, virtualKey: 0, keyDown: false)
      else { return false }
      down.flags = []
      up.flags = []
      down.keyboardSetUnicodeString(stringLength: buffer.count, unicodeString: buffer)
      down.postToPid(pid)
      up.postToPid(pid)
      buffer.removeAll(keepingCapacity: true)
      return true
    }
    for scalar in text.unicodeScalars {
      if buffer.count + scalar.utf16.count > 18 && !send() { return false }
      buffer.append(contentsOf: scalar.utf16)
    }
    return send()
  }
}
final class App: NSObject, NSApplicationDelegate, NSWindowDelegate, NSMenuDelegate, ObservableObject
{
  @Published var shortcutsEnabled = true
  @Published var paused = false
  @Published var elapsed = 0
  @Published var literal = false
  @Published var literalNext = false
  @Published var expanded = false
  @Published var reviewMessage = ""
  @Published var level = 0
  @Published var showMicTest = false
  var retryTarget: Target?
  var retryCount: Int?
  var forceReview = false
  var sessionStart = Date()
  var inserting = false
  var pendingPaste: PasteLease?
  var noticeTimer: Timer?, observation: Timer?
  @Published var pendingCorrections = [Correction]()
  @Published var suggestion: Correction?
  @Published var learning = UserDefaults.standard.object(forKey: "learnEdits") as? Bool ?? false {
    didSet {
      UserDefaults.standard.set(learning, forKey: "learnEdits")
      if !learning {
        dismissSuggestion()
        pendingCorrections.removeAll()
        observation?.invalidate()
        UserDefaults.standard.removeObject(forKey: "correctionVotes")
      }
    }
  }
  let downloads = Downloads()
  let usage = Usage()
  @Published var entries = [Entry]()
  @Published var snippets = [Entry]()
  @Published var trial = ""
  @Published var libraryErrors = [Bool:String]()
  @Published var status = "Ready"
  @Published var snippet = ""
  @Published var result = ""
  let wave = WaveHistory()
  @Published var overlaySize = OverlaySize(rawValue: UserDefaults.standard.string(forKey: "overlaySize") ?? "") ?? .small {
    didSet { UserDefaults.standard.set(overlaySize.rawValue, forKey: "overlaySize") }
  }
  @Published var listening = false
  @Published var rtl = false
  @Published var busy = false
  @Published var voice = UserDefaults.standard.bool(forKey: "voice") {
    didSet { UserDefaults.standard.set(voice, forKey: "voice") }
  }
  @Published var shortcut = Shortcut(rawValue: UserDefaults.standard.string(forKey: "shortcut") ?? "")
    ?? (UserDefaults.standard.bool(forKey: "alt") ? .option : .fn) {
    didSet { UserDefaults.standard.set(shortcut.rawValue, forKey: "shortcut") }
  }
  @Published var activation = Activation(rawValue: UserDefaults.standard.string(forKey: "activation") ?? "")
    ?? (UserDefaults.standard.object(forKey: "tapMode") as? Bool == false ? .hold : .automatic) {
    didSet { UserDefaults.standard.set(activation.rawValue, forKey: "activation") }
  }
  var pressedAt: TimeInterval = 0
  var stopHint: String { String(format:L("Press %@ again to stop"),shortcut.rawValue) }
  @Published var liveTyping = UserDefaults.standard.bool(forKey: "liveTyping") {
    didSet { UserDefaults.standard.set(liveTyping, forKey: "liveTyping") }
  }
  @Published var language = UserDefaults.standard.string(forKey: "language") ?? "" {
    didSet { UserDefaults.standard.set(language, forKey: "language") }
  }
  @Published var showingDraft = false
  var draft: LiveDraft?
  @Published private(set) var trusted = AXIsProcessTrusted()
  private let permissions = Logger(subsystem: "org.tinywhis.desktop", category: "Permissions")
  lazy var accessPanel = AccessPanel()
  private var permissionCheck: Timer?
  var mentions = SkillMentions(names: [])
  var inputPeak: Double?
  let microphoneTest = MicrophoneTest()
  var micWatch: Timer?
  var lastBuffer: TimeInterval?
  var micStarted = 0.0
  var providerWarning: String?
  var capture: Capture?, target: Target?, bar: NSStatusItem!, panel: NSPanel!, window: NSWindow!
  @Published var handsFree = false
  var monitors = [Any](), held = false, expiry: Timer?, timeout: Timer?
  func applicationDidFinishLaunching(_ note: Notification) {
    signal(SIGPIPE, SIG_IGN)
    #if MINI
    if !downloads.codes.contains(language) { language = downloads.preferred }
    #else
    ModelSetup.speech.restore()
    ModelSetup.text.restore()
    #endif
    loadLibrary()
    bar = NSStatusBar.system.statusItem(withLength: 28)
    let icon = NSImage(contentsOf: resources.appendingPathComponent("mark.svg"))
    icon?.size = NSSize(width: 21, height: 21)
    icon?.isTemplate = true
    bar.button?.image = icon
    if icon == nil { bar.button?.title = "TW" }
    bar.button?.toolTip = "TinyWhis"
    bar.menu = statusMenu()
    window = NSWindow(
      contentRect: NSRect(x: 0, y: 0, width: 780, height: 530),
      styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered,
      defer: false)
    window.contentView = NSHostingView(rootView: SettingsView(app: self).ignoresSafeArea())
    window.title = "TinyWhis"
    window.titleVisibility = .hidden
    window.titlebarAppearsTransparent = true
    window.backgroundColor = .windowBackgroundColor
    window.contentMinSize = NSSize(width: 780, height: 530)
    window.setFrameAutosaveName("TinyWhisSettings")
    if !window.setFrameUsingName("TinyWhisSettings") { window.center() }
    window.isReleasedWhenClosed = false
    window.delegate = self
    panel = SpeechPanel(
      contentRect: NSRect(origin: .zero, size: overlaySize.size),
      styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
    panel.hidesOnDeactivate = false
    panel.becomesKeyOnlyIfNeeded = true
    panel.isOpaque = false
    panel.backgroundColor = .clear
    panel.level = .floating
    panel.ignoresMouseEvents = true
    panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    panel.contentView = NSHostingView(rootView: Overlay(app: self))
    permissions.notice("Accessibility granted: \(self.trusted, privacy: .public)")
    install()
    permissionCheck = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
      guard let self, self.window.isVisible || !self.trusted else { return }
      self.refreshAccess()
    }
    permissionCheck?.tolerance = 0.25
    NSWorkspace.shared.notificationCenter.addObserver(
      self, selector: #selector(cancel), name: NSWorkspace.willSleepNotification, object: nil)
    show()
  }
  func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool
  {
    show()
    return true
  }
  func statusMenu() -> NSMenu {
    let menu = NSMenu()
    menu.delegate = self
    menu.addItem(withTitle: L("Show TinyWhis"), action: #selector(toggleWindow), keyEquivalent: "")
      .target = self
    menu.addItem(.separator())
    for (title,action,key) in [
      (shortcutsEnabled ? "Disable shortcut" : "Enable shortcut", #selector(enableShortcut), "d"),
      ("Literal next recording", #selector(queueLiteral), "l"),
      (paused ? "Resume" : "Pause", #selector(togglePause), "p"),
      ("Test microphone", #selector(openTest), "m")
    ] {
      let item=menu.addItem(withTitle:L(title),action:action,keyEquivalent:key)
      item.target=self
      if action == #selector(queueLiteral) { item.state=literalNext ? .on : .off }
    }
    let languages=NSMenu()
    #if MINI
    let codes = downloads.codes
    #else
    let codes = [""] + downloads.mapping.keys.filter({ downloads.installed.contains(downloads.mapping[$0]!) }).sorted()
    #endif
    for code in codes {
      let title=code.isEmpty ? L("Automatic") : interfaceLanguage.localizedString(forIdentifier:code) ?? code
      let item=languages.addItem(withTitle:title,action:#selector(setLanguage(_:)),keyEquivalent:"")
      item.target=self
      item.representedObject=code
      item.state=code == language ? .on : .off
    }
    let label=language.isEmpty ? L("Automatic") : interfaceLanguage.localizedString(forIdentifier:language) ?? language
    menu.addItem(withTitle:L("Spoken language")+" · "+label,action:nil,keyEquivalent:"").submenu=languages
    menu.addItem(.separator())
    menu.addItem(
      withTitle: L("Quit TinyWhis"), action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"
    ).target = NSApp
    return menu
  }
  @objc func enableShortcut() { shortcutsEnabled.toggle() }
  @objc func queueLiteral() { literalNext.toggle() }
  @objc func openTest() { show(); showMicTest = true }
  @objc func setLanguage(_ sender: NSMenuItem) {
    if !busy,let code=sender.representedObject as? String {language=code}
  }
  @objc func togglePause() {
    guard listening,let capture else {return}
    if paused {
      do {
        try capture.audio.start()
        lastBuffer=ProcessInfo.processInfo.systemUptime
        paused=false
        status="Listening…"
      } catch { fail(localizedFailure(error.localizedDescription, fallback:"Check microphone access and the selected input device.")) }
    } else {
      capture.audio.pause()
      paused=true
      status="Paused"
    }
  }
  var settingsVisible: Bool { window.isVisible && !window.isMiniaturized && !NSApp.isHidden }
  func menuNeedsUpdate(_ menu: NSMenu) {
    let fresh=statusMenu()
    menu.removeAllItems()
    for item in fresh.items { fresh.removeItem(item);menu.addItem(item) }
    menu.items.first?.title = L(settingsVisible ? "Hide TinyWhis" : "Show TinyWhis")
  }
  @objc func toggleWindow() {
    if settingsVisible { window.performClose(nil) } else { show() }
  }
  func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
  func windowWillClose(_ notification: Notification) {
    microphoneTest.stop()
    accessPanel.orderOut(nil)
    NSApp.setActivationPolicy(.accessory)
  }
  func refreshAccess() {
    let current = AXIsProcessTrusted()
    guard trusted != current else { return }
    trusted = current
    permissions.notice("Accessibility granted: \(current, privacy: .public)")
    if current { accessPanel.orderOut(nil) } else { cancel() }
    install()
  }
  @objc func show() {
    refreshAccess()
    NSApp.setActivationPolicy(.regular)
    NSApp.unhide(nil)
    if window.isMiniaturized { window.deminiaturize(nil) }
    NSApp.activate(ignoringOtherApps: true)
    window.makeKeyAndOrderFront(nil)
  }
  func install() {
    for monitor in monitors { NSEvent.removeMonitor(monitor) }
    monitors.removeAll()
    let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .keyUp]
    if let m = NSEvent.addGlobalMonitorForEvents(
      matching: mask, handler: { [weak self] e in self?.key(e) })
    {
      monitors.append(m)
    }
    if let m = NSEvent.addLocalMonitorForEvents(
      matching: mask,
      handler: { [weak self] e in
        self?.key(e)
        return e
      })
    {
      monitors.append(m)
    }
  }
  func key(_ event: NSEvent) {
    if event.type == .keyDown && !event.isARepeat && event.modifierFlags.intersection([.control,.option,.command,.shift]) == [.control,.option] {
      if event.keyCode == 37 && !busy { queueLiteral(); notice(literalNext ? "Literal next recording" : "Formatting enabled"); return }
      if event.keyCode == 35 && listening { togglePause(); return }
      if event.keyCode == 15 && listening { expanded.toggle(); presentOverlay(for:target); return }
    }
    if shortcutsEnabled || listening, let down = shortcut.pressed(event) {
      guard down != held, event.type != .keyDown || !event.isARepeat else { return }
      held = down
      if down && listening && handsFree {
        handsFree = false
        finish()
      } else if down {
        pressedAt = event.timestamp
        start()
      } else if listening && !handsFree {
        if activation.locks(after: event.timestamp - pressedAt) {
          handsFree = true
        } else {
          finish()
        }
      }
      return
    }
    if event.type == .keyDown {
      if event.keyCode == 9 && event.modifierFlags.contains([.control, .option]) && !result.isEmpty
        && !busy && !inserting
      {
        if let field = Target.focused() {
          if let original=retryTarget,CFEqual(original.element,field.element) {
            guard let before=retryCount, field.count == before,let range=original.range,range.length==0,
              field.range==range, field.string(NSRange(location:range.location,length:result.utf16.count)) != result
            else { notice("Field changed. Check it before copying the result."); return }
          }
          retryTarget=field
          retryCount=field.count
          deliver(result, to: field) { ok in
            if ok { self.result = ""; self.status = "Inserted" }
            else { self.notice("Couldn’t confirm insertion. Check the field.") }
          }
        }
        return
      }
      if event.keyCode == 53 && expanded { expanded=false;presentOverlay(for:target);return }
      if event.keyCode == 53 || (held && !inserting) { cancel() }
      return
    }
    if held && listening && [56, 60].contains(event.keyCode) && event.modifierFlags.contains(.shift)
    {
      handsFree = true
      return
    }
  }
  func start() {
    guard !busy, !inserting else { return }
    microphoneTest.stop()
    dismissSuggestion()
    observation?.invalidate()
    refreshAccess()
    target = Target.focused()
    guard trusted else {
      notice("Allow TinyWhis in System Settings → Accessibility.")
      return
    }
    guard let field = target else {
      notice("Place the cursor in a text field.")
      return
    }
    guard !field.secure else {
      notice("Secure field. Recording blocked.")
      target = nil
      return
    }
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
      notice("Enable Microphone in TinyWhis to dictate.")
      return
    }
    inputPeak = nil
    lastBuffer = nil
    providerWarning = nil
    let c = Capture()
    capture = c
    busy = true
    listening = true
    snippet = ""
    rtl = false
    status = "Starting microphone…"
    wave.reset()
    forceReview=false
    paused=false
    expanded=false
    elapsed=0
    sessionStart=Date()
    literal=literalNext || appList("literalApps").contains(frontBundle)
    literalNext=false
    let terminal = field.isTerminal
    let models = ModelSettings()
    let t3 = NSWorkspace.shared.frontmostApplication?.bundleIdentifier == "com.t3tools.t3code"
    mentions = t3 && !terminal && !literal ? .installed() : SkillMentions(names: [])
    draft = liveTyping && !models.whisper && !terminal && !literal && !(field.isElectron && UserDefaults.standard.bool(forKey:"noClipboard")) ? LiveDraft(field) : nil
    showingDraft = false
    c.callback = { [weak self, weak c] data in
      guard let self, let c, self.capture === c else { return }
      self.receive(data)
    }
    presentOverlay(for: field)
    do {
      try c.start(voice: voice, language: language, terminal: terminal, models: models, literal:literal)
      micStarted = ProcessInfo.processInfo.systemUptime
      micWatch = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
        guard let self, self.listening else { return }
        self.elapsed=Int(Date().timeIntervalSince(self.sessionStart))
        if self.paused { return }
        let now = ProcessInfo.processInfo.systemUptime
        if let last = self.lastBuffer, now - last > 3 {
          self.providerWarning = "Microphone stopped. Inserted the words captured so far."
          self.finish()
        } else if self.lastBuffer == nil && now - self.micStarted > 6 {
          self.fail("Microphone didn’t start. Check the input device in Sound settings.")
        }
      }
      timeout = Timer.scheduledTimer(withTimeInterval: 299, repeats: false) { _ in
        self.forceReview = true
        self.finish()
      }
    } catch { fail(localizedFailure(error.localizedDescription, fallback:"Check microphone access and the selected input device.")) }
  }
  func receive(_ data: [String: Any]) {
    if let peak = data["inputPeak"] as? Double {
      if lastBuffer == nil && listening { status = "Listening…" }
      lastBuffer = ProcessInfo.processInfo.systemUptime
      level=Int(min(100,peak*200))
      inputPeak = max(inputPeak ?? 0, peak)
    }
    if let warning = data["warning"] as? String {
      providerWarning = warning
      if warning.contains("detection stalls") {forceReview=true;status=warning}
    }
    if let msg = data["error"] as? String {
      fail(localizedFailure(msg, fallback:"Dictation failed. Check the microphone and language pack."))
      return
    }
    if let peaks = data["peaks"] as? [Double], listening {
      wave.append(peaks)
    }
    if let l = data["language"] as? String {
      rtl = Locale.Language(identifier: l).characterDirection == .rightToLeft
    }
    if let s = data["partial"] as? String, !s.isEmpty {
      snippet = mentions.expand(s)
      if listening { draft?.preview(snippet, app: self) }
    }
    if let final = data["final"] as? String {
      #if MINI
      if listening { capture?.stop(cancel: false) }
      let formatted = literal ? final : systemText(final, entries: entries, snippets: target?.isTerminal == true ? [] : snippets)
      let s = mentions.expand(formatted)
      #else
      let s = mentions.expand(final)
      #endif
      let dest = target
      let live = draft
      let review = forceReview || data["review"] as? Bool == true
      let previous=live?.initialCount ?? dest?.count
      reset()
      if s.isEmpty {
        live?.discard(app: self)
        if let inputPeak {
          if inputPeak == 0 { notice("Silent input. Check your microphone and mute switch.") }
          else if inputPeak < 0.02 && !voice { notice("Very quiet input. Enable Boost quiet speech in Settings.") }
          else { notice("Sound detected, but no words recognized. Check your spoken language.") }
        } else { notice("No audio received. Check your microphone input.") }
        return
      }
      #if !MINI
      downloads.scan()
      #endif
      let complete: (Bool) -> Void = { inserted in
        self.usage.record(data, inserted: inserted)
        if inserted {
          self.status = "Inserted"
          if let warning = self.providerWarning { self.notice(localizedFailure(warning, fallback:"Check the language and formatting settings.")) }
          self.result = ""
          return
        }
        self.retryTarget = dest
        self.retryCount = previous
        self.reviewMessage = review ? (self.elapsed >= 299 ? "Recording limit reached. Review before inserting." : "Check the spoken language before inserting.") : "Check the original field before retrying."
        self.result = s
        self.notice(self.reviewMessage)
        self.expiry?.invalidate()
        self.expiry = Timer.scheduledTimer(withTimeInterval: 300, repeats: false) { _ in self.result = "" }
      }
      if review, let live {
        live.discard(app:self) { removed in
          complete(false)
          if !removed {self.reviewMessage="Draft may remain. Check the original field."; self.notice(self.reviewMessage)}
        }
      } else if review { complete(false) }
      else if let live { live.commit(s, app: self, completion: complete) }
      else if let dest { deliver(s, to: dest, completion: complete) } else { complete(false) }
    }
  }
  func finish() {
    guard listening else { return }
    listening = false
    status = "Finishing…"
    micWatch?.invalidate()
    timeout?.invalidate()
    capture?.stop(cancel: false)
    timeout=Timer.scheduledTimer(withTimeInterval:TimeInterval(60+elapsed*2),repeats:false){[weak self] _ in
      self?.fail("Decoder timed out. Try a smaller model.")
    }
  }
  func reset() {
    micWatch?.invalidate()
    timeout?.invalidate()
    handsFree = false
    paused=false
    expanded=false
    panel.ignoresMouseEvents=true
    panel.orderOut(nil)
    capture = nil
    draft = nil
    showingDraft = false
    busy = false
    listening = false
    snippet = ""
    target = nil
  }
  @objc func cancel() {
    held = false
    guard busy else { return }
    capture?.stop(cancel: true)
    let live=draft
    reset()
    status = "Cancelled"
    live?.discard(app:self) { [weak self] removed in
      if !removed {self?.notice("Draft may remain. Check the original field.")}
    }
  }
  func fail(_ msg: String) {
    cancel()
    notice(msg)
  }
  func applicationWillTerminate(_ note: Notification) {
    #if !MINI
    ModelSetup.text.stop()
    #endif
    pendingPaste?.restore()
    capture?.stop(cancel: true)
  }
}
