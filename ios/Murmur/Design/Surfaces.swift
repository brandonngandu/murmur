import SwiftUI

// MARK: - Atmosphere

/// A soft pastel wash with film grain: the air behind onboarding, Serendipity and the recorder.
struct Atmosphere: View {
    enum Mood { case mist, sky, warm }
    var mood: Mood = .mist
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // Glows live in an overlay so their fixed sizes never widen the layout around them.
        base
            .overlay {
                ZStack {
                    Circle().fill(glowA).frame(width: 460, height: 460).blur(radius: 110).offset(x: -150, y: -280)
                    Circle().fill(glowB).frame(width: 420, height: 420).blur(radius: 120).offset(x: 160, y: 260)
                    Circle().fill(glowC).frame(width: 300, height: 300).blur(radius: 100).offset(x: 120, y: -40)
                }
            }
            .overlay { Grain() }
            .clipped()
            .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    private var dark: Bool { scheme == .dark }
    private var base: Color {
        switch mood {
        case .mist: dark ? Color(hex: 0x101218) : Color(hex: 0xE6E9F1)
        case .sky: dark ? Color(hex: 0x0E1519) : Color(hex: 0xEDF7FA)
        case .warm: dark ? Color(hex: 0x17110F) : Color(hex: 0xF6EFEA)
        }
    }
    private var glowA: Color {
        switch mood {
        case .mist: dark ? Color(hex: 0x262D44) : Color(hex: 0xC3CCE3)
        case .sky: dark ? Color(hex: 0x16303A) : Color(hex: 0xCFEAF6)
        case .warm: dark ? Color(hex: 0x3A1C12) : Color(hex: 0xF9D2BE)
        }
    }
    private var glowB: Color {
        switch mood {
        case .mist: dark ? Color(hex: 0x1D2130) : Color(hex: 0xF7F8FB)
        case .sky: dark ? Color(hex: 0x1A2230) : Color(hex: 0xF8FAFD)
        case .warm: dark ? Color(hex: 0x2A1A22) : Color(hex: 0xFBF7F4)
        }
    }
    private var glowC: Color {
        switch mood {
        case .mist: dark ? Color(hex: 0x2B2338) : Color(hex: 0xD7D3EA)
        case .sky: dark ? Color(hex: 0x14262B) : Color(hex: 0xDFF3F7)
        case .warm: dark ? Color(hex: 0x40200F) : Color(hex: 0xF7C9A9)
        }
    }
}

/// Film grain, tiled. Makes flat colour feel like paper.
struct Grain: View {
    var opacity: Double = 0.55
    var body: some View {
        Image("Grain")
            .resizable(resizingMode: .tile)
            .opacity(opacity)
            .blendMode(.overlay)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

// MARK: - Blob

/// The living orange shape: Murmur's "go" button. It drifts gently, and swells with your voice.
struct Blob: View {
    /// 0…1: extra movement, e.g. the microphone level.
    var energy: CGFloat = 0
    var colors: [Color] = [.emberLight, .emberDeep]

    var body: some View {
        TimelineView(.animation) { ctx in
            let t: Double = ctx.date.timeIntervalSinceReferenceDate
            Canvas { g, size in
                let path = Self.shape(in: size, t: t, energy: Double(energy))
                let grad = Gradient(colors: colors)
                g.fill(path, with: .linearGradient(grad, startPoint: .zero, endPoint: CGPoint(x: size.width, y: size.height)))
            }
        }
        .accessibilityHidden(true)
    }

    static func shape(in size: CGSize, t: Double, energy: Double) -> Path {
        let cx: Double = size.width / 2
        let cy: Double = size.height / 2
        let r: Double = min(size.width, size.height) / 2 * 0.86
        var path = Path()
        let n = 72
        for i in 0...n {
            let a: Double = Double(i) / Double(n) * 2 * .pi
            let w1: Double = 0.050 * sin(3 * a + t * 1.3)
            let w2: Double = 0.035 * sin(5 * a - t * 1.7)
            let w3: Double = 0.025 * sin(2 * a + t * 0.9)
            let w4: Double = energy * 0.09 * sin(7 * a + t * 7)
            let rr: Double = r * (1 + w1 + w2 + w3 + w4)
            let p = CGPoint(x: cx + rr * cos(a), y: cy + rr * sin(a))
            if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
        }
        path.closeSubpath()
        return path
    }
}

/// A tappable blob with a soft press.
struct BlobButton: View {
    var size: CGFloat = 76
    var energy: CGFloat = 0
    var symbol: String?
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Blob(energy: energy)
                if let symbol {
                    Image(systemName: symbol)
                        .font(.system(size: size * 0.3, weight: .semibold))
                        .foregroundStyle(.white)
                }
            }
            .frame(width: size, height: size)
            .shadow(color: Color.ember.opacity(0.3), radius: 16, y: 8)
        }
        .buttonStyle(CardPressStyle())
    }
}

// MARK: - Brand

/// Murmur's mark: a small breath of sound inside a circle.
struct LogoGlyph: View {
    var size: CGFloat = 34
    var color: Color = .ink.opacity(0.55)

    var body: some View {
        ZStack {
            Circle().strokeBorder(color, lineWidth: max(1, size / 26))
            HStack(spacing: size * 0.07) {
                ForEach(Array([0.28, 0.5, 0.72, 0.5, 0.28].enumerated()), id: \.offset) { _, h in
                    Capsule().fill(color).frame(width: size * 0.065, height: size * CGFloat(h))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// The faint wordmark at the top of the home screen.
struct Wordmark: View {
    var size: CGFloat = 30
    var body: some View {
        Text("murmur")
            .font(.display(size, weight: .semibold))
            .italic()
            .tracking(-size * 0.03)
            .foregroundStyle(Color.ink.opacity(0.12))
            .accessibilityLabel("Murmur")
    }
}

// MARK: - Controls

/// mymind's white pill: white capsule, orange content.
struct PillLabel: View {
    let title: String
    let symbol: String
    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 14, weight: .semibold))
            Text(title).font(.system(size: 16, weight: .semibold))
        }
        .foregroundStyle(Color.ember)
        .padding(.horizontal, 15)
        .frame(height: 40)
        .background(Color.card, in: .capsule)
        .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
    }
}

/// The orange circle with a plus.
struct PlusCircle: View {
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: "plus")
            .font(.system(size: size * 0.45, weight: .medium))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(Color.ember, in: .circle)
            .shadow(color: Color.ember.opacity(0.3), radius: 8, y: 3)
    }
}

/// Small, tracked capitals above a headline.
struct Eyebrow: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 13, weight: .medium))
            .tracking(2.2)
            .foregroundStyle(Color.ink.opacity(0.8))
    }
}

/// A big serif headline set tight, as mymind does.
struct Headline: View {
    let text: String
    var size: CGFloat = 44
    var alignment: TextAlignment = .center
    init(_ text: String, size: CGFloat = 44, alignment: TextAlignment = .center) {
        self.text = text; self.size = size; self.alignment = alignment
    }
    var body: some View {
        Text(text)
            .font(.display(size))
            .tracking(-size * 0.035)
            .multilineTextAlignment(alignment)
            .foregroundStyle(Color.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Grey explanatory text under a headline.
struct Lede: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text)
            .font(.system(size: 17))
            .lineSpacing(5)
            .multilineTextAlignment(.center)
            .foregroundStyle(Color.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}
