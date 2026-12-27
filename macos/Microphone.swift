import Foundation

// Process the mono 16 kHz stream after conversion. No microphone route changes,
// noise gate or speech threshold. Quiet consonants must reach the decoder.
struct MicrophoneLeveler {
  private var previous: Float = 0
  private var filtered: Float = 0
  private var gain: Float = 1

  mutating func process(_ data: UnsafeMutableBufferPointer<Float>) {
    var offset = 0
    while offset < data.count {
      let end = min(offset + 160, data.count)
      var peak: Float = 0
      for i in offset..<end {
        let input = data[i].isFinite ? data[i] : 0
        filtered = input - previous + 0.975 * filtered
        previous = input
        data[i] = filtered
        peak = max(peak, abs(filtered))
      }
      let desired = min(40, 0.34 / max(peak, 0.0001))
      // Drop gain quickly for loud onsets and recover over ~180 ms.
      let next = gain + (desired - gain) * (desired < gain ? 0.92 : 0.055)
      let step = (next - gain) / Float(end - offset)
      for i in offset..<end {
        gain += step
        let sample = data[i] * gain
        let magnitude = abs(sample)
        if magnitude > 0.8 {
          data[i] = (sample < 0 ? -1 : 1) * (1 - 0.2 / (1 + 5 * (magnitude - 0.8)))
        } else { data[i] = sample }
      }
      gain = next
      offset = end
    }
  }
}
