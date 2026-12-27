import SwiftUI

enum OverlaySize: String, CaseIterable {
  case small = "Small", medium = "Medium", large = "Large"
  var width: CGFloat {
    switch self { case .small: 204; case .medium: 256; case .large: 316 }
  }
  var height: CGFloat {
    switch self { case .small: 64; case .medium: 76; case .large: 92 }
  }
  var size: CGSize { CGSize(width: width, height: height) }
}

// Each sample represents 10 ms of microphone audio. Scroll on the display clock
// with one tap buffer of headroom to absorb irregular audio callback timing.
final class WaveHistory {
  private var samples = [Double]()
  private var end: TimeInterval = 0

  func reset() { samples.removeAll(keepingCapacity: true); end = 0 }

  func append(_ peaks: [Double], at now: TimeInterval = ProcessInfo.processInfo.systemUptime) {
    let next = end + Double(peaks.count) * 0.01
    end = abs(now - next) > 0.2 ? now : next + (now - next) * 0.08
    for peak in peaks {
      let level = min(1, sqrt(max(0, peak)) * 1.65)
      let last = samples.last ?? 0
      samples.append(last + (level - last) * (level > last ? 0.65 : 0.24))
    }
    if samples.count > 240 { samples.removeFirst(samples.count - 240) }
  }

  func level(at time: TimeInterval) -> Double {
    let index = Double(samples.count - 1) + (time - end) * 100
    guard index >= 0, index < Double(samples.count) else { return 0 }
    let lower = Int(index)
    let upper = min(samples.count - 1, lower + 1)
    return samples[lower] + (samples[upper] - samples[lower]) * (index - Double(lower))
  }
}

struct Waveform: NSViewRepresentable {
  let history: WaveHistory?
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  func makeNSView(context: Context) -> WaveView { WaveView(history) }
  func updateNSView(_ view: WaveView, context: Context) { view.history = reduceMotion ? nil : history }
}

// A nonactivating floating panel may never receive SwiftUI animation ticks.
final class WaveView: NSView {
  var history: WaveHistory? {
    didSet {
      guard history !== oldValue else { return }
      updateClock()
      needsDisplay = true
    }
  }
  private var timer: Timer?
  init(_ history: WaveHistory?) {
    self.history = history
    super.init(frame: .zero)
  }
  required init?(coder: NSCoder) { nil }
  override func viewDidMoveToWindow() {
    super.viewDidMoveToWindow()
    updateClock()
  }
  private func updateClock() {
    timer?.invalidate()
    guard window != nil, history != nil else { return }
    let clock = Timer(timeInterval: 1.0 / 60, repeats: true) { [weak self] tick in
      guard let self else { tick.invalidate(); return }
      if self.window?.isVisible == true { self.needsDisplay = true }
    }
    timer = clock
    RunLoop.main.add(clock, forMode: .common)
  }

  override func draw(_ dirtyRect: NSRect) {
    let now = ProcessInfo.processInfo.systemUptime - 0.105
    guard let context = NSGraphicsContext.current?.cgContext, !bounds.isEmpty else { return }
    let mid = bounds.midY
    let steps = max(80, Int(bounds.width * 0.65))
    let level = history?.level(at: now) ?? 0
    let phase = history == nil ? 0 : now * 3.2
    let amplitude = history == nil ? 1 : 0.09 + 0.91 * min(1, sqrt(level) * 1.4)
    let layers = mid < 22 ? 18 : 32
    context.saveGState()
    context.clip(to: bounds)
    context.beginTransparencyLayer(in: bounds, auxiliaryInfo: nil)
    context.setLineWidth(mid < 22 ? 0.55 : 0.75)
    for layer in 0..<layers {
      let t = Double(layer) / Double(layers - 1)
      context.setStrokeColor(ink.withAlphaComponent(0.30 + 0.50 * t).cgColor)
      context.beginPath()
      for step in 0...steps {
        let u = Double(step) / Double(steps)
        let taper = sin(.pi * u)
        let curve = 0.66 * sin(18*u - 3*t - phase) + 0.28 * cos(29*u + 5*t + phase)
        let y = mid - taper * taper * mid * amplitude * curve
        let point = CGPoint(x: u * bounds.width, y: y)
        if step == 0 { context.move(to: point) } else { context.addLine(to: point) }
      }
      context.strokePath()
    }
    context.setBlendMode(.destinationIn)
    context.drawLinearGradient(Self.fade, start: .zero, end: CGPoint(x: bounds.width, y: 0), options: [])
    context.endTransparencyLayer()
    context.restoreGState()
  }

  private static let fade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
    colors: [NSColor.clear.cgColor, NSColor.white.cgColor, NSColor.white.cgColor,
      NSColor.clear.cgColor] as CFArray, locations: [0, 0.22, 0.78, 1])!
}

struct Overlay: View {
  @Environment(\.accessibilityReduceMotion) private var reduceMotion
  @ObservedObject var app: App
  var body: some View {
    let size = app.overlaySize
    Group {
      if let edit = app.suggestion, !app.busy {
        VStack(spacing: 8) {
          HStack {
            Text(edit.from).foregroundStyle(.secondary)
            Image(systemName: "arrow.right").font(.caption)
            Text(edit.to).fontWeight(.semibold)
          }.lineLimit(1).truncationMode(.middle).help("\(edit.from) → \(edit.to)")
          HStack(spacing: 14) {
            Button("Dismiss") { app.ignoreCorrection(edit) }.buttonStyle(.plain)
            Button("Add to Dictionary") { app.acceptSuggestion() }.buttonStyle(.borderedProminent)
          }
        }.padding(.horizontal, 12).frame(width: 292, height: 84)
          .background(canvas, in: RoundedRectangle(cornerRadius: 16))
      } else if !app.busy {
        Text(L(app.status)).multilineTextAlignment(.center).lineLimit(3).padding(12)
          .frame(width: 292).background(canvas, in: RoundedRectangle(cornerRadius: 16))
      } else {
        let hint = app.listening && app.handsFree
        let preview = !app.snippet.isEmpty
        VStack(spacing: hint ? 3 : 5) {
          HStack {
            Text(String(format:"%d:%02d",app.elapsed/60,app.elapsed%60)).monospacedDigit()
            if app.paused { Text("Paused") }
            if app.literal { Text("Literal") }
            if app.elapsed >= 269 { Text("Recording ends soon").foregroundStyle(.orange) }
          }.font(.caption)
          if app.listening && app.status == "Starting microphone…" {
            Text(L(app.status)).font(.system(size: 12, weight: .medium))
          } else {
            Waveform(history: app.wave).frame(height: size.height * (hint && preview ? 0.31 : 0.43))
          }
          if app.expanded {
            ScrollView { Text(app.snippet).frame(maxWidth:.infinity,alignment:.leading) }
          } else if preview {
            Text(app.snippet.replacingOccurrences(of: "\n", with: " "))
              .font(.system(size: size == .large ? 14 : 12))
              .foregroundStyle(.primary).lineLimit(1).truncationMode(.head).frame(maxWidth: size.width - 24)
              .id(app.snippet)
              .transition(reduceMotion ? .identity : .asymmetric(
                insertion: .offset(y:8).combined(with:.opacity).combined(with:.blur),
                removal:.opacity))
              .environment(\.layoutDirection, app.rtl ? .rightToLeft : .leftToRight)
          }
          if app.forceReview && app.elapsed < 299 { Text(L(app.status)).font(.caption) } else if hint {
            Text(app.stopHint).font(.system(size: 11, weight: .medium))
              .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
              .frame(maxWidth: size.width - 24)
          }
        }.animation(reduceMotion ? nil : .easeOut(duration:0.19), value: app.snippet)
          .padding(.horizontal, 12).frame(width: app.expanded ? 480 : size.width, height: app.expanded ? 280 : size.height+20)
          .background(canvas, in: RoundedRectangle(cornerRadius: size.height * 0.31, style: .continuous))
      }
    }
  }
}

private struct CaptionBlur: ViewModifier {
  let radius: CGFloat
  func body(content: Content) -> some View { content.blur(radius:radius) }
}
private extension AnyTransition {
  static var blur: AnyTransition {
    .modifier(active:CaptionBlur(radius:4), identity:CaptionBlur(radius:0))
  }
}
