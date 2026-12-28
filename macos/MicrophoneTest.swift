import AVFoundation
import SwiftUI

final class MicrophoneTest: ObservableObject {
  @Published var running = false
  @Published var level = 0.0
  @Published var message = ""
  private var capture: Capture?
  private var timer: Timer?
  private var peaks = [Double]()

  func start(boost: Bool) {
    guard !running else { return }
    guard AVCaptureDevice.authorizationStatus(for: .audio) == .authorized else {
      message = "Allow microphone access on the Dictation screen."
      return
    }
    let input = Capture()
    capture = input
    peaks = []
    level = 0
    running = true
    message = "Speak softly for five seconds. Audio stays in the meter."
    input.callback = { [weak self, weak input] data in
      guard let self, let input, self.capture === input else { return }
      if let error = data["error"] as? String { self.stop(); self.message = error; return }
      if let values = data["peaks"] as? [Double], let peak = values.max() {
        self.peaks.append(peak)
        self.level = min(1, max(0, 1 + log10(max(peak, 0.0001)) / 3))
      }
    }
    do {
      try input.start(voice: boost, language: "", terminal: false, models: ModelSettings(), meterOnly: true)
      timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
        self?.stop()
      }
    } catch { stop(); message = localizedFailure(error.localizedDescription, fallback:"Check microphone access and the selected input device.") }
  }

  static func summary(_ peaks: [Double]) -> String {
    guard !peaks.isEmpty else { return "No audio received. Check the input device." }
    let sorted = peaks.sorted()
    if sorted.last == 0 { return "Silent input. Check your mute switch." }
    if sorted[Int(Double(sorted.count) * 0.9)] < 0.02 {
      return "Very low input. Move closer or turn on quiet speech boost."
    }
    return "Microphone signal detected."
  }

  func stop() {
    guard running else { return }
    timer?.invalidate()
    capture?.stop(cancel: true)
    capture = nil
    running = false
    message = Self.summary(peaks)
  }
}

struct MicrophoneControls: View {
  @ObservedObject var test: MicrophoneTest
  @Binding var boost: Bool
  var body: some View {
    HStack {
      Toggle("Boost quiet speech", isOn: $boost).toggleStyle(.switch).disabled(test.running)
      Spacer()
      Button(test.running ? "Stop test" : "Test microphone") {
        if test.running { test.stop() } else { test.start(boost: boost) }
      }
    }
    if test.running { ProgressView(value: test.level).tint(ice).accessibilityLabel("Microphone").accessibilityValue(String(Int(test.level*100))+"%") }
    Text(L(test.message.isEmpty ? "Raises soft voices and limits loud peaks. Background sounds may be louder too." : test.message))
      .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
      .onDisappear { test.stop() }
      .onChange(of: boost) { test.message = "" }
  }
}
