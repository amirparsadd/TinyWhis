#if MINI
import Speech
import SwiftUI

struct ModelSettings { let whisper = false }

final class Downloads: ObservableObject {
  let codes = SFSpeechRecognizer.supportedLocales().filter {
    SFSpeechRecognizer(locale: $0)?.supportsOnDeviceRecognition == true
  }.map(\.identifier).sorted()

  var preferred: String {
    codes.first(where: { $0 == Locale.current.identifier })
      ?? codes.first(where: { $0 == "en_US" || $0 == "en-US" }) ?? codes.first ?? ""
  }
}

struct Languages: View {
  @Binding var selection: String
  @ObservedObject var store: Downloads
  var body: some View {
    VStack(alignment: .leading, spacing: 16) {
      SettingRow {
        Text("Spoken language")
        Spacer()
        LanguagePicker(store: store, selection: $selection)
      }
      Text("Only languages supported on device by Apple Speech are listed. macOS may need to download speech data.")
      SpeechPermission()
      Spacer()
    }
  }
}

struct SpeechPermission: View {
  @State private var status = SFSpeechRecognizer.authorizationStatus()
  var body: some View {
    Group {
      if status != .authorized {
        SettingRow {
          Text("Speech recognition")
          Spacer()
          Button(status == .notDetermined ? "Allow" : "Open Settings") {
            if status == .notDetermined {
              SFSpeechRecognizer.requestAuthorization { value in
                DispatchQueue.main.async { status = value }
              }
            } else {
              NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_SpeechRecognition")!)
            }
          }
        }
      }
    }.onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
      status = SFSpeechRecognizer.authorizationStatus()
    }
  }
}

final class SystemSpeech {
  let recognizer: SFSpeechRecognizer
  let request: SFSpeechAudioBufferRecognitionRequest
  let task: SFSpeechRecognitionTask

  static func makeRequest(punctuate: Bool) -> SFSpeechAudioBufferRecognitionRequest {
    let request = SFSpeechAudioBufferRecognitionRequest()
    request.requiresOnDeviceRecognition = true
    request.shouldReportPartialResults = true
    request.addsPunctuation = punctuate
    return request
  }

  init(language: String, punctuate: Bool, emit: @escaping ([String: Any]) -> Void) throws {
    func failure(_ text: String) -> NSError {
      NSError(domain: "Speech", code: 1, userInfo: [NSLocalizedDescriptionKey: text])
    }
    guard SFSpeechRecognizer.authorizationStatus() == .authorized else {
      throw failure("Allow Speech Recognition in TinyWhis Mini.")
    }
    guard !language.isEmpty, let engine = SFSpeechRecognizer(locale: Locale(identifier: language)),
      engine.supportsOnDeviceRecognition, engine.isAvailable else {
      throw failure("On-device speech is unavailable. Check your language in macOS Dictation settings.")
    }
    recognizer = engine
    request = Self.makeRequest(punctuate: punctuate)
    let start = Date()
    task = engine.recognitionTask(with: request) { result, error in
      if let result, result.isFinal {
        let text = result.bestTranscription.formattedString
        emit(["final": text, "raw": text, "language": language, "model": "Apple Speech",
              "seconds": Date().timeIntervalSince(start)])
      } else if let error {
        emit(["error": error.localizedDescription])
      } else if let result {
        emit(["partial": result.bestTranscription.formattedString, "language": language])
      }
    }
  }
}

func checkSystemWords(_ text: String) throws {
  var names = Set<String>()
  for line in text.split(whereSeparator: \.isNewline) {
    let fields = line.components(separatedBy: "|").map { $0.trimmingCharacters(in: .whitespaces) }
    guard !fields.contains(""), names.insert(fields[0].lowercased()).inserted else {
      throw NSError(domain: "Library", code: 1, userInfo: [NSLocalizedDescriptionKey:
        "Choose a unique name without line breaks or vertical bars."])
    }
  }
}

func systemText(_ text: String, entries: [Entry], snippets: [Entry]) -> String {
  let endings = CharacterSet(charactersIn: ".!?؟。").union(.whitespacesAndNewlines)
  let trigger = text.trimmingCharacters(in: endings)
  if let match = snippets.first(where: {
    $0.name.trimmingCharacters(in: endings).caseInsensitiveCompare(trigger) == .orderedSame
  }) { return match.content }
  var spellings = [String: String]()
  for entry in entries {
    for name in [entry.name] + entry.content.components(separatedBy: "\n") where !name.isEmpty {
      spellings[name.lowercased()] = entry.name
    }
  }
  guard !spellings.isEmpty else { return text }
  let alternatives = spellings.keys.sorted { $0.count > $1.count }
    .map(NSRegularExpression.escapedPattern).joined(separator: "|")
  guard let regex = try? NSRegularExpression(pattern: #"(?<!\w)(?:\#(alternatives))(?!\w)"#, options: .caseInsensitive) else { return text }
  let output = NSMutableString(string: text)
  for match in regex.matches(in: text, range: NSRange(location: 0, length: output.length)).reversed() {
    if let replacement = spellings[output.substring(with: match.range).lowercased()] {
      output.replaceCharacters(in: match.range, with: replacement)
    }
  }
  return output as String
}
#endif
