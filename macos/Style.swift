import SwiftUI

let ice = Color(red: 0.47, green: 0.64, blue: 1)

extension View {
  func surface(radius: CGFloat = 13) -> some View {
    background(Color(white: 0.059), in: RoundedRectangle(cornerRadius: radius, style: .continuous))
  }
}

struct OLEDBackground: View {
  // Tile one small texture so microphone updates never regenerate the noise.
  private static let grain: Image = {
    let side = 192
    let bytes = (0..<(side * side)).map { _ in UInt8.random(in: 0...255) }
    let bitmap = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 8,
      bytesPerRow: side, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: [],
      provider: CGDataProvider(data: Data(bytes) as CFData)!, decode: nil,
      shouldInterpolate: false, intent: .defaultIntent)!
    return Image(decorative: bitmap, scale: 2)
  }()

  var body: some View {
    RadialGradient(colors: [Color(red: 0.045, green: 0.056, blue: 0.085), .black],
      center: UnitPoint(x: 0.52, y: 0.13), startRadius: 0, endRadius: 350)
      .overlay(Self.grain.resizable(resizingMode: .tile).interpolation(.none).opacity(0.022))
      .allowsHitTesting(false).accessibilityHidden(true)
  }
}
