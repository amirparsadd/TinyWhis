import SwiftUI

let ink = NSColor(name: nil) { appearance in
  if appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua {
    return NSColor(srgbRed: 0.53, green: 0.72, blue: 1, alpha: 1)
  }
  return NSColor(srgbRed: 0.14, green: 0.27, blue: 0.78, alpha: 1)
}
let ice = Color(nsColor: ink)
let canvas = Color(nsColor: .windowBackgroundColor)
let paper = Color(nsColor: .textBackgroundColor)

extension View {
  func surface(radius: CGFloat = 10) -> some View {
    let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
    return background(paper, in: shape)
      .overlay(shape.strokeBorder(Color.primary.opacity(0.09)).allowsHitTesting(false))
  }
}
