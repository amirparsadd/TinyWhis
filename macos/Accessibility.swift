import AppKit
import SwiftUI

final class AppDragIcon: NSImageView, NSDraggingSource {
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func resetCursorRects() { addCursorRect(bounds, cursor: .openHand) }

  func dragItem() -> NSDraggingItem {
    let item = NSDraggingItem(pasteboardWriter: Bundle.main.bundleURL as NSURL)
    item.setDraggingFrame(bounds, contents: image)
    return item
  }

  override var mouseDownCanMoveWindow: Bool { false }

  override func mouseDown(with event: NSEvent) {
    beginDraggingSession(with: [dragItem()], event: event, source: self)
  }

  func draggingSession(
    _ session: NSDraggingSession, sourceOperationMaskFor context: NSDraggingContext
  )
    -> NSDragOperation
  {
    context == .outsideApplication ? .copy : []
  }
}

private struct AppIcon: NSViewRepresentable {
  func makeNSView(context: Context) -> AppDragIcon {
    let icon = AppDragIcon()
    icon.image = NSWorkspace.shared.icon(forFile: Bundle.main.bundlePath)
    icon.imageScaling = .scaleProportionallyUpOrDown
    icon.setAccessibilityLabel("Drag TinyWhis to Accessibility")
    return icon
  }
  func updateNSView(_ view: AppDragIcon, context: Context) {}
}

final class AccessPanel: NSPanel {
  init() {
    super.init(
      contentRect: NSRect(x: 0, y: 0, width: 218, height: 176),
      styleMask: [.titled, .closable, .nonactivatingPanel, .fullSizeContentView],
      backing: .buffered, defer: false)
    isReleasedWhenClosed = false
    hidesOnDeactivate = false
    titlebarAppearsTransparent = true
    titleVisibility = .hidden
    isMovableByWindowBackground = true
    backgroundColor = .black
    appearance = NSAppearance(named: .darkAqua)
    level = .floating
    collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
    contentView = NSHostingView(
      rootView:
        VStack(spacing: 8) {
          AppIcon().frame(width: 76, height: 76)
          Text("Drag TinyWhis into the\nAccessibility list.").multilineTextAlignment(.center)
            .font(.system(size: 14, weight: .medium))
        }.padding(.top, 14).frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea().preferredColorScheme(.dark))
  }

  func present(on screen: NSScreen?) {
    if let area = screen?.visibleFrame {
      setFrameOrigin(NSPoint(x: area.minX + 16, y: area.midY - frame.height / 2))
    }
    orderFrontRegardless()
  }
}

extension App {
  func openAccessibility() {
    refreshAccess()
    guard !trusted else { return }
    let url = URL(
      string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")!
    if NSWorkspace.shared.open(url) {
      accessPanel.present(on: window.screen ?? NSScreen.main)
    }
  }
}
