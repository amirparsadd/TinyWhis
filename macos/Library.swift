import AVFoundation
import SwiftUI

let snippetsURL = dictionary.deletingLastPathComponent().appendingPathComponent("snippets.json")
struct Entry: Identifiable {
  let id = UUID()
  var name = ""
  var content = ""
}
enum Page: String, CaseIterable {
  case home = "Dictation"
  case dictionary = "Dictionary"
  case snippets = "Snippets"
  case languages = "Languages"
  case preferences = "Settings"
  case advanced = "Advanced"
  var icon: String {
    switch self {
    case .home: return "waveform"
    case .dictionary: return "book.closed"
    case .snippets: return "text.quote"
    case .languages: return "globe"
    case .advanced: return "chart.bar"
    case .preferences: return "gearshape"
    }
  }
}
struct SettingRow<Content: View>: View {
  @ViewBuilder var content: () -> Content
  var body: some View {
    HStack(spacing: 12) { content() }.padding(.horizontal, 16).frame(
      maxWidth: .infinity, minHeight: 56, alignment: .leading
    ).surface()
  }
}
struct SettingsView: View {
  @ObservedObject var app: App
  @AppStorage("interfaceLocale") private var interfaceLocale = ""
  @State var page = Page.home
  @AccessibilityFocusState private var headingFocused: Bool
  @AppStorage("noClipboard") private var noClipboard = false
  @AppStorage("literalApps") private var literalApps = ""
  @State private var search = ""
  @State private var editingSnippet = false
  @AppStorage("whisperEnabled") private var whisper = false
  @State private var edit: Entry?
  @State private var removing: Entry?
  @State private var error = ""
  @State private var mic = AVCaptureDevice.authorizationStatus(for: .audio)
  var body: some View {
    HStack(spacing: 0) {
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 7) {
          Image(
            nsImage: NSImage(contentsOf: resources.appendingPathComponent("mark.svg")) ?? NSImage()
          ).renderingMode(.template).resizable().foregroundStyle(ice).frame(width: 31, height: 31)
          Image(
            nsImage: NSImage(contentsOf: resources.appendingPathComponent("wordmark.svg"))
              ?? NSImage()
          ).renderingMode(.template).resizable().frame(width: 108, height: 30)
        }.padding(.leading, 8).padding(.bottom, 27)
        ForEach(Page.allCases, id: \.self) { p in
          Button {
            page = p
            search = ""
            error = ""
          } label: {
            HStack(spacing: 11) {
              Image(systemName: p.icon).foregroundStyle(page == p ? ice : Color.secondary).frame(width: 18)
              Text(LocalizedStringKey(p.rawValue)).fontWeight(.medium)
              if p == .dictionary && !app.pendingCorrections.isEmpty {
                Text(String(app.pendingCorrections.count)).font(.caption.bold()).foregroundStyle(ice)
                  .padding(.horizontal, 6).padding(.vertical, 2).background(.blue.opacity(0.18), in: Capsule())
              }
              Spacer()
            }.padding(.horizontal, 12).frame(height: 37).background(
              page == p ? ice.opacity(0.13) : .clear,
              in: RoundedRectangle(cornerRadius: 10)
            ).contentShape(Rectangle())
          }.buttonStyle(.plain).foregroundStyle(page == p ? ice : Color.primary)
            .accessibilityLabel(Text(LocalizedStringKey(p.rawValue)))
            .accessibilityIdentifier("nav."+p.rawValue)
            .accessibilityAddTraits(page == p ? .isSelected : [])
        }
        Spacer()
        Menu {
          Button("Quit TinyWhis") { NSApp.terminate(nil) }
        } label: {
          Label("TinyWhis", systemImage: "ellipsis.circle")
        }.menuStyle(.borderlessButton).frame(width: 100).foregroundStyle(.secondary).padding(
          .leading, 9)
      }.padding(.horizontal, 14).padding(.top, 49).padding(.bottom, 20).frame(width: 194)
        .background(canvas)
      Divider()
      VStack(alignment: .leading, spacing: 22) {
        HStack {
          Text(LocalizedStringKey(page.rawValue)).accessibilityAddTraits(.isHeader).accessibilityFocused($headingFocused).font(.system(size: 27, weight: .semibold)).tracking(-0.8)
          if page == .home {
            Spacer()
            #if MINI
            Label("Apple Speech", systemImage: "cpu").foregroundStyle(ice)
            #else
            Button { page = .preferences } label: {
              Label(whisper ? "Local Whisper" : "TinyASR", systemImage: "cpu")
                .font(.system(size: 12, weight: .medium)).foregroundStyle(ice)
                .padding(.vertical, 7)
            }.buttonStyle(.plain).accessibilityLabel("Change model providers").help("Change model providers")
            #endif
          }
          if page != .home { Spacer() }
          if page == .dictionary || page == .snippets {
            Button {
              editingSnippet = page == .snippets
              edit = Entry()
            } label: {
              Label(page == .dictionary ? "Add word" : "Add snippet", systemImage: "plus").padding(
                .horizontal, 5)
            }.controlSize(.large).buttonStyle(.borderedProminent).tint(blue)
          }
        }.frame(height: 36)
        if !error.isEmpty { Text(error).foregroundStyle(.red) }
        switch page {
        case .home: ScrollView { VStack(spacing: 18) { home } }
        case .languages: Languages(selection: $app.language, store: app.downloads).disabled(app.busy)
        case .advanced: Advanced(usage: app.usage, downloads: app.downloads, app: app)
        case .preferences: preferences
        default: library
        }
        Spacer(minLength: 0)
      }.padding(.horizontal, 34).padding(.top, 48).padding(.bottom, 26).frame(
        maxWidth: .infinity, maxHeight: .infinity
      )
    }.frame(minWidth: 780, minHeight: 530).background(paper)
      .environment(\.locale, interfaceLocale.isEmpty ? Locale.current : Locale(identifier:interfaceLocale))
      .environment(\.layoutDirection, (interfaceLocale.isEmpty ? Locale.current : Locale(identifier:interfaceLocale)).language.characterDirection == .rightToLeft ? .rightToLeft : .leftToRight)
      .sheet(item: $edit) { entry in
        EntryEditor(entry: entry, snippet: editingSnippet) { entry in
          try app.update(entry, snippet: editingSnippet, remove: false)
        }
      }
      .alert(
        "Remove this entry?",
        isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }),
        presenting: removing
      ) { item in
        Button("Remove", role: .destructive) {
          do { try app.update(item, snippet: page == .snippets, remove: true) } catch let e {
            error = libraryFailure(e)
          }
        }
        Button("Cancel", role: .cancel) {}
      } message: { item in
        Text(item.name)
      }
      .onReceive(
        NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)
      ) { _ in
        app.refreshAccess()
        mic = AVCaptureDevice.authorizationStatus(for: .audio)
      }
      .onChange(of: page) {
        headingFocused = true
      }
      .onChange(of: app.showMicTest) {
        if app.showMicTest {
          app.showMicTest=false
          page = .preferences
          if !app.busy { app.microphoneTest.start(boost:app.voice) }
        }
      }
      .onChange(of: app.result) { showRecoveryIfNeeded() }
      .onChange(of: edit?.id) { showRecoveryIfNeeded() }
      .onChange(of: removing?.id) { showRecoveryIfNeeded() }
  }
  private func showRecoveryIfNeeded() {
    if !app.result.isEmpty && edit == nil && removing == nil { page = .home }
  }
  @ViewBuilder var home: some View {
    VStack(spacing: 15) {
      Waveform(history: app.listening ? app.wave : nil)
        .frame(maxWidth: .infinity).frame(height: 76).accessibilityHidden(true)
      HStack(spacing: 7) {
        Text(app.activation == .hold ? "Hold" : app.activation == .toggle ? "Tap" : "Tap or hold")
        Text(app.shortcut.rawValue).font(.system(size: 16, weight: .medium)).padding(
          .horizontal, 10
        ).padding(.vertical, 4).background(
          canvas, in: RoundedRectangle(cornerRadius: 7)
        ).overlay(RoundedRectangle(cornerRadius: 7).stroke(Color.primary.opacity(0.15)))
        Text("to dictate")
      }.font(.system(size: 20, weight: .medium))
      if app.busy {
        Text(app.handsFree ? app.stopHint : L(app.status)).foregroundStyle(ice)
        if app.listening {
          ProgressView(value:Double(app.level),total:100).accessibilityLabel("Microphone").accessibilityValue(String(app.level)+"%")
        }
      } else {
        Text(LocalizedStringKey(app.activation.help)).foregroundStyle(.secondary)
      }
    }.frame(maxWidth: .infinity).padding(.vertical, 16)
    if !app.result.isEmpty {
      VStack(alignment: .leading, spacing: 10) {
        Text(L(app.reviewMessage)).fontWeight(.medium)
        ScrollView { Text(app.result).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
          .frame(maxHeight: 90)
        Text("Focus a field and press ⌃⌥V within five minutes.").foregroundStyle(.secondary)
        HStack {
          Button("Copy") {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString(app.result, forType: .string)
            app.notice("Copied")
          }
          Button("Discard") { app.result = "" }
        }
      }.padding(16).surface()
    }
    #if MINI
    SpeechPermission()
    #endif
    if mic != .authorized {
      SettingRow {
        Image(systemName: "mic")
        VStack(alignment: .leading) {
          Text("Microphone")
          Text("To hear you while you dictate.").font(.callout).foregroundStyle(.secondary)
        }
        Spacer()
        Button(mic == .notDetermined ? "Allow" : "Open Settings") {
          if mic == .notDetermined {
            AVCaptureDevice.requestAccess(for: .audio) { _ in
              DispatchQueue.main.async { mic = AVCaptureDevice.authorizationStatus(for: .audio) }
            }
          } else {
            openPrivacy("Microphone")
          }
        }
      }
    }
    if !app.trusted {
      SettingRow {
        Image(systemName: "keyboard")
        VStack(alignment: .leading) {
          Text("Accessibility")
          Text("To type in the field you’re using.").font(.callout).foregroundStyle(.secondary)
        }
        Spacer()
        Button("Open Settings") { app.openAccessibility() }
      }
    }
    if app.trusted && mic == .authorized && app.result.isEmpty {
      VStack(alignment: .leading, spacing: 12) {
        HStack {
          Label("Try dictation", systemImage: "text.cursor").font(.headline)
          Spacer()
          if !app.trial.isEmpty { Button("Clear") { app.trial = "" }.buttonStyle(.plain).foregroundStyle(ice) }
        }
        TextField("Click here, then use your dictation key…", text: $app.trial, axis: .vertical)
          .textFieldStyle(.plain).font(.system(size: 15)).lineLimit(3...7)
      }.padding(18).surface()
    }
  }
  func openPrivacy(_ key: String) {
    NSWorkspace.shared.open(
      URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_" + key)!)
  }
  var preferences: some View {
    ScrollView {
    VStack(alignment: .leading, spacing: 10) {
      SettingRow {
        Text("Interface language")
        Spacer()
        Picker("Interface language", selection: $interfaceLocale) {
          Text("System").tag("")
          Text("English").tag("en")
          Text("فارسی").tag("fa")
        }.labelsHidden().accessibilityLabel("Interface language").frame(width:170)
      }
      Text("Recording").font(.headline).padding(.top, 12)
      SettingRow {
        VStack(alignment: .leading, spacing: 5) {
          MicrophoneControls(test: app.microphoneTest, boost: $app.voice)
        }.padding(.vertical, 12)
      }
      SettingRow {
        Text("Dictation key")
        Spacer()
        Picker("Dictation key", selection: $app.shortcut) {
          ForEach(Shortcut.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
        }.labelsHidden().accessibilityLabel("Dictation key").frame(width: 170)
      }
      SettingRow {
        Text("Activation")
        Spacer()
        Picker("Activation", selection: $app.activation) {
          ForEach(Activation.allCases, id: \.self) { Text(LocalizedStringKey($0.rawValue)).tag($0) }
        }.labelsHidden().accessibilityLabel("Activation").frame(width: 170)
      }
      SettingRow {
        Toggle("Type live in the focused field", isOn: $app.liveTyping).toggleStyle(.switch).disabled(whisper)
      }
      Toggle("Never use the clipboard for insertion",isOn:$noClipboard)
      Text("Electron editors use the clipboard. If disabled, copy the result manually.").foregroundStyle(.secondary)
      TextField("Literal apps · comma-separated bundle IDs", text:$literalApps)
      Text("⌃⌥L Literal next time · ⌃⌥P Pause or resume · ⌃⌥R Expand preview").foregroundStyle(.secondary)
      Text(LocalizedStringKey(whisper ? "Local Whisper returns text when you stop recording." : "Live typing revises your draft as you speak. With selected text or an unsupported editor, the preview stays in the overlay.")).font(.callout).foregroundStyle(.secondary)
      SettingRow {
        Text("Overlay size")
        Spacer()
        Picker("Overlay size", selection: $app.overlaySize) {
          ForEach(OverlaySize.allCases, id: \.self) { size in Text(LocalizedStringKey(size.rawValue)).tag(size) }
        }.labelsHidden().accessibilityLabel("Overlay size").pickerStyle(.segmented).frame(width: 218)
      }
      SettingRow {
        Text("Spoken language")
        Spacer()
        LanguagePicker(store: app.downloads, selection: $app.language)
        #if !MINI
        Button("Downloads") { page = .languages }
        #endif
      }
      #if !MINI
      Text("Automatic detection uses your installed languages.").foregroundStyle(.secondary)
      Divider().padding(.vertical, 8)
      ProviderSettings()
      #endif
      SettingRow {
        Text("Usage and learning")
        Spacer()
        Button("Advanced") { page = .advanced }
      }
    }.disabled(app.busy)
    }
  }
  @ViewBuilder var library: some View {
    let entries = page == .snippets ? app.snippets : app.entries
    let list = entries.filter {
      search.isEmpty || $0.name.localizedCaseInsensitiveContains(search)
        || $0.content.localizedCaseInsensitiveContains(search)
    }.sorted {
      $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending
    }
    let snippet = page == .snippets
    LibraryTools(app:app,snippet:snippet)
    if !entries.isEmpty || !search.isEmpty {
      TextField("Search", text: $search).textFieldStyle(.roundedBorder).controlSize(.large)
    }
    if !snippet && search.isEmpty && !app.pendingCorrections.isEmpty {
      VStack(alignment: .leading, spacing: 8) {
        Text("Suggested spellings").font(.headline)
        ScrollView {
          VStack(spacing: 6) {
            ForEach(app.pendingCorrections, id: \.self) { edit in
              SettingRow {
                Text(edit.from).foregroundStyle(.secondary).lineLimit(2).help(edit.from)
                Image(systemName: "arrow.right").foregroundStyle(ice)
                Text(edit.to).fontWeight(.medium).lineLimit(2).help(edit.to)
                Spacer()
                Button("Compare") { compare(edit.from,edit.to) }
                Button("Dismiss") { app.ignoreCorrection(edit) }
                Button("Add") { app.acceptSuggestion(edit) }.buttonStyle(.borderedProminent).tint(blue)
              }
            }
          }
        }.frame(height: min(124, CGFloat(app.pendingCorrections.count) * 62))
      }
    }
    if list.isEmpty && !search.isEmpty {
      ContentUnavailableView.search(text: search)
    } else if list.isEmpty {
      VStack(spacing: 13) {
        Image(systemName: page.icon).font(.system(size: 32, weight: .light)).foregroundStyle(
          Color.secondary)
        Text(snippet ? "No snippets yet" : "Your dictionary is empty").font(
          .system(size: 17, weight: .medium))
        Text(
          snippet
            ? "Say a short phrase to insert a longer piece of text."
            : "Add names and terms you want spelled a specific way."
        ).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(width: 285).fixedSize(
          horizontal: false, vertical: true)
      }.frame(maxWidth: .infinity, maxHeight: .infinity).padding(.bottom, 48)
    } else {
      ScrollView {
        LazyVStack(spacing: 7) {
          ForEach(list) { item in
            SettingRow {
              Button {
                editingSnippet = snippet; edit = item
              } label: {
                VStack(alignment: .leading, spacing: 4) {
                  Text(item.name).fontWeight(.medium).lineLimit(1)
                  if !item.content.isEmpty {
                    Text(item.content.replacingOccurrences(of: "\n", with: snippet ? " " : " · "))
                      .foregroundStyle(.secondary).lineLimit(1)
                  }
                }.frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
              }.buttonStyle(.plain).accessibilityLabel(L("Edit") + " " + item.name)
              Menu {
                Button("Compare") { compare(item.name,item.content) }
                Button("Edit") { editingSnippet = snippet; edit = item }
                Button("Remove", role: .destructive) { removing = item }
              } label: {
                Image(systemName: "ellipsis").accessibilityLabel(item.name)
              }.accessibilityLabel(L("Actions for") + " " + item.name).menuStyle(.borderlessButton).menuIndicator(.hidden).frame(width: 26)
            }
          }
        }
      }
    }
  }
}
struct EntryEditor: View {
  @State var entry: Entry
  let snippet: Bool
  let save: (Entry) throws -> Void
  @Environment(\.dismiss) var dismiss
  @State var error = ""
  @FocusState var focus: Bool
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Text(snippet ? "Snippet" : "Dictionary word").font(.title2.bold())
      Text(snippet ? "Spoken phrase" : "Preferred spelling").fontWeight(.medium)
      TextField(snippet ? "Spoken phrase" : "Preferred spelling", text: $entry.name).labelsHidden().accessibilityLabel(Text(LocalizedStringKey(snippet ? "Spoken phrase" : "Preferred spelling"))).textFieldStyle(.roundedBorder).controlSize(.large).focused(
        $focus)
      Text(snippet ? "Insert this text" : "Other spellings · Optional").fontWeight(.medium)
      TextEditor(text: $entry.content).accessibilityLabel(Text(LocalizedStringKey(snippet ? "Insert this text" : "Other spellings"))).scrollContentBackground(.hidden).padding(9).frame(height: 92)
        .background(paper, in: RoundedRectangle(cornerRadius: 9))
      if !snippet { Text("Enter one spelling per line.").foregroundStyle(.secondary) }
      if !error.isEmpty { Text(error).foregroundStyle(.red) }
      HStack {
        Spacer()
        Button("Cancel") { dismiss() }.keyboardShortcut(.cancelAction)
        Button("Save") {
          do {
            try save(entry)
            dismiss()
          } catch let e { error = libraryFailure(e) }
        }.keyboardShortcut(.defaultAction).disabled(
          entry.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      }
    }.padding(26).frame(width: 414).background(canvas).onAppear {
      focus = true
    }
  }
}
