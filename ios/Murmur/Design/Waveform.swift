import SwiftUI

/// Static waveform drawn from stored peaks, with optional playback progress.
struct WaveformView: View {
    var peaks: [Float]
    var progress: Double = 1
    var bars: Int = 36
    var color: Color = .ember
    var dimmed: Color = Color.ember.opacity(0.28)

    var body: some View {
        Canvas { ctx, size in
            let values = resample(peaks, to: bars)
            let gap: CGFloat = 2
            let w = max(1.5, (size.width - gap * CGFloat(bars - 1)) / CGFloat(bars))
            for (i, v) in values.enumerated() {
                let h = max(3, CGFloat(v) * size.height)
                let x = CGFloat(i) * (w + gap)
                let rect = CGRect(x: x, y: (size.height - h) / 2, width: w, height: h)
                let played = Double(i) / Double(bars) < progress
                ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .color(played ? color : dimmed))
            }
        }
        .accessibilityHidden(true)
    }

    private func resample(_ p: [Float], to n: Int) -> [Float] {
        guard !p.isEmpty else { return Array(repeating: 0.12, count: n) }
        let mx = max(p.max() ?? 1, 0.05)
        return (0..<n).map { i in
            let a = Int(Double(i) / Double(n) * Double(p.count))
            let b = max(a + 1, Int(Double(i + 1) / Double(n) * Double(p.count)))
            let seg = p[min(a, p.count - 1)..<min(b, p.count)]
            return max(0.08, (seg.max() ?? 0) / mx)
        }
    }
}

/// Live, scrolling waveform for the recorder.
struct LiveWaveform: View {
    var levels: [Float]
    var color: Color = .ember

    var body: some View {
        Canvas { ctx, size in
            let count = 48
            let gap: CGFloat = 3
            let w = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            let recent = Array(levels.suffix(count))
            let pad = count - recent.count
            for i in 0..<count {
                let v: CGFloat = i < pad ? 0.04 : CGFloat(recent[i - pad])
                let h = max(4, min(1, v * 1.8) * size.height)
                let rect = CGRect(x: CGFloat(i) * (w + gap), y: (size.height - h) / 2, width: w, height: h)
                let age = Double(i) / Double(count)
                ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .color(color.opacity(0.35 + 0.65 * age)))
            }
        }
        .accessibilityHidden(true)
    }
}
