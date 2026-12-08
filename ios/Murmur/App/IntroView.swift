import SwiftUI

/// The first second of Murmur: a breath of sound that becomes your mind.
/// Dots rise into a waveform, the name appears, and the waveform opens like a lens onto your cards.
struct IntroView: View {
    var onFinish: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0
    @State private var breathe = false

    private let heights: [CGFloat] = [0.20, 0.38, 0.62, 0.46, 0.80, 0.52, 0.30, 0.16]

    var body: some View {
        ZStack {
            Color("LaunchBackground").ignoresSafeArea()

            VStack(spacing: 34) {
                HStack(spacing: 10) {
                    ForEach(heights.indices, id: \.self) { i in
                        Capsule()
                            .fill(LinearGradient(colors: [.emberLight, .emberDeep], startPoint: .top, endPoint: .bottom))
                            .frame(width: 13, height: barHeight(i))
                            .animation(.spring(response: 0.55, dampingFraction: 0.55).delay(Double(i) * 0.045), value: phase)
                            .animation(.easeInOut(duration: 0.9).delay(Double(i) * 0.06).repeatForever(autoreverses: true), value: breathe)
                    }
                }
                .frame(height: 140)
                .scaleEffect(phase >= 3 ? 9 : 1)
                .blur(radius: phase >= 3 ? 24 : 0)

                Text("Murmur")
                    .font(.system(size: 40, weight: .medium, design: .serif))
                    .tracking(phase >= 2 ? 0.5 : 6)
                    .opacity(phase == 2 ? 1 : 0)
                    .offset(y: phase >= 2 ? 0 : 8)
                    .animation(.easeOut(duration: 0.5), value: phase)
            }
        }
        .opacity(phase >= 3 ? 0 : 1)
        .animation(.easeIn(duration: 0.45), value: phase >= 3)
        .sensoryFeedback(.impact(flexibility: .soft, intensity: 0.7), trigger: phase) { _, new in new == 1 }
        .allowsHitTesting(phase < 3)
        .task { await run() }
    }

    private func barHeight(_ i: Int) -> CGFloat {
        switch phase {
        case 0: 13
        default: 13 + heights[i] * (breathe ? 112 : 127)
        }
    }

    private func run() async {
        if reduceMotion {
            phase = 2
            try? await Task.sleep(for: .seconds(0.6))
            phase = 3
            try? await Task.sleep(for: .seconds(0.45))
            onFinish()
            return
        }
        try? await Task.sleep(for: .seconds(0.15))
        phase = 1
        try? await Task.sleep(for: .seconds(0.35))
        breathe = true
        phase = 2
        try? await Task.sleep(for: .seconds(0.95))
        withAnimation(.easeIn(duration: 0.5)) { phase = 3 }
        try? await Task.sleep(for: .seconds(0.42))
        onFinish()
    }
}
