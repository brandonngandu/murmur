import SwiftUI

/// A stored voice note's shape, with optional playback progress.
/// Unplayed bars are quiet ink; played bars are ember.
struct WaveformView: View {
    var peaks: [Float]
    var progress: Double = 0
    var bars: Int = 36
    var played: Color = .ember
    var unplayed: Color = .primary.opacity(0.22)
    /// When there is no playback (cards), the whole wave is drawn in this.
    var tint: Color?

    var body: some View {
        Canvas { ctx, size in
            let values = resample(peaks, to: bars)
            let gap: CGFloat = max(1.5, size.width / CGFloat(bars) * 0.38)
            let w = max(1.5, (size.width - gap * CGFloat(bars - 1)) / CGFloat(bars))
            for (i, v) in values.enumerated() {
                let h = max(w, CGFloat(v) * size.height)
                let x = CGFloat(i) * (w + gap)
                let rect = CGRect(x: x, y: (size.height - h) / 2, width: w, height: h)
                let isPlayed = Double(i) / Double(bars) < progress
                let color = tint ?? (isPlayed ? played : unplayed)
                ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .color(color))
            }
        }
        .accessibilityHidden(true)
    }

    private func resample(_ p: [Float], to n: Int) -> [Float] {
        guard !p.isEmpty else { return Array(repeating: 0.1, count: n) }
        let mx = max(p.max() ?? 1, 0.05)
        return (0..<n).map { i in
            let a = Int(Double(i) / Double(n) * Double(p.count))
            let b = max(a + 1, Int(Double(i + 1) / Double(n) * Double(p.count)))
            let seg = p[min(a, p.count - 1)..<min(b, p.count)]
            return max(0.1, (seg.max() ?? 0) / mx)
        }
    }
}

/// The recorder's live waveform: newest sound enters on the right in ember and cools to ink as it moves left.
struct LiveWaveform: View {
    var levels: [Float]
    var paused = false

    var body: some View {
        Canvas { ctx, size in
            let count = 56
            let gap: CGFloat = 3
            let w = (size.width - gap * CGFloat(count - 1)) / CGFloat(count)
            let recent = Array(levels.suffix(count))
            let pad = count - recent.count
            for i in 0..<count {
                let v: CGFloat = i < pad ? 0 : CGFloat(recent[i - pad])
                let h = max(w, min(1, v * 1.6) * size.height)
                let rect = CGRect(x: CGFloat(i) * (w + gap), y: (size.height - h) / 2, width: w, height: h)
                let age = Double(i) / Double(count - 1) // 0 oldest … 1 newest
                let color: Color
                if paused { color = Color.secondary.opacity(0.35) }
                else if age > 0.9 { color = Color.ember }
                else { color = Color.primary.opacity(0.12 + 0.5 * age) }
                ctx.fill(Path(roundedRect: rect, cornerRadius: w / 2), with: .color(color))
            }
        }
        .animation(.linear(duration: 0.08), value: levels.count)
        .accessibilityHidden(true)
    }
}
