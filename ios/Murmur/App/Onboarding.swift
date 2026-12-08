import SwiftUI
import AVFoundation
import Speech

/// First run. Six quiet pages, one idea each, moved along by the living orange blob.
struct OnboardingView: View {
    var onFinish: () -> Void

    @State private var page = 0
    @State private var forward = true
    @State private var asking = false
    private let last = 5

    var body: some View {
        ZStack {
            Atmosphere(mood: .mist)

            Group {
                switch page {
                case 0: WelcomePage()
                case 1: VoicePage()
                case 2: OrganizePage()
                case 3: SearchPage()
                case 4: QuietPage()
                default: ListenPage()
                }
            }
            .id(page)
            .transition(.asymmetric(
                insertion: .push(from: forward ? .trailing : .leading).combined(with: .opacity),
                removal: .push(from: forward ? .trailing : .leading).combined(with: .opacity)))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(.bottom, 120)

            VStack(spacing: 14) {
                Spacer()
                if page == last {
                    Button("I’ll do this later") { onFinish() }
                        .font(.system(size: 17))
                        .foregroundStyle(Color.ink.opacity(0.7))
                }
                ZStack {
                    BlobButton(size: page == last ? 84 : 74, symbol: page == last ? "mic.fill" : nil) { next() }
                        .disabled(asking)
                        .accessibilityLabel(page == last ? "Allow microphone" : "Continue")
                    HStack {
                        Button { back() } label: {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 20, weight: .medium))
                                .frame(width: 44, height: 44)
                        }
                        .opacity(page == 0 ? 0 : 1)
                        .disabled(page == 0)
                        .accessibilityLabel("Back")
                        Spacer()
                        Button("Skip") { onFinish() }
                            .font(.system(size: 16, weight: .medium))
                            .opacity(page == last ? 0 : 1)
                            .disabled(page == last)
                    }
                    .foregroundStyle(Color.ink.opacity(0.6))
                    .padding(.horizontal, 22)
                }
                PageDots(count: last + 1, current: page)
                    .padding(.bottom, 6)
            }
        }
        .sensoryFeedback(.impact(flexibility: .soft), trigger: page)
        .onAppear {
            if let p = LaunchArgs.value("-onboardPage"), let n = Int(p) { page = min(max(n, 0), last) }
        }
    }

    private func next() {
        if page == last {
            asking = true
            Task { @MainActor in
                _ = await AVAudioApplication.requestRecordPermission()
                _ = await withCheckedContinuation { c in SFSpeechRecognizer.requestAuthorization { c.resume(returning: $0) } }
                onFinish()
            }
            return
        }
        forward = true
        withAnimation(.murmur) { page += 1 }
    }

    private func back() {
        guard page > 0 else { return }
        forward = false
        withAnimation(.murmur) { page -= 1 }
    }
}

private struct PageDots: View {
    let count: Int
    let current: Int
    var body: some View {
        HStack(spacing: 6) {
            ForEach(0..<count, id: \.self) { i in
                Capsule()
                    .fill(i == current ? Color.ink.opacity(0.7) : Color.ink.opacity(0.18))
                    .frame(width: i == current ? 16 : 6, height: 6)
            }
        }
        .animation(.murmur, value: current)
        .accessibilityHidden(true)
    }
}

// MARK: - Pages

private struct WelcomePage: View {
    @State private var on = false
    var body: some View {
        ZStack {
            // A soft rainbow halo behind a white moon.
            Circle()
                .fill(AngularGradient(colors: [Color(hex: 0xF9D98B), Color(hex: 0xF4A6C8), Color(hex: 0xB9A6F2),
                                               Color(hex: 0x9FD3F5), Color(hex: 0xF9D98B)], center: .center))
                .frame(width: 400, height: 400)
                .blur(radius: 34)
                .opacity(on ? 0.9 : 0)
                .rotationEffect(.degrees(on ? 40 : 0))
                .animation(.easeInOut(duration: 6).repeatForever(autoreverses: true), value: on)
            Circle().fill(.white).frame(width: 380, height: 380)
                .shadow(color: .white.opacity(0.8), radius: 20)
            VStack(spacing: 22) {
                LogoGlyph(size: 38)
                Text("Welcome to\nyour quiet\nplace to think")
                    .font(.display(42))
                    .tracking(-1.6)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(Color(hex: 0x16171A))
            }
            .scaleEffect(on ? 1 : 0.94)
            .opacity(on ? 1 : 0)
            .animation(.murmur.delay(0.1), value: on)
        }
        .onAppear { on = true }
    }
}

private struct PageText: View {
    let title: String
    let lede: String
    var body: some View {
        VStack(spacing: 18) {
            Headline(title, size: 44)
            Lede(lede).padding(.horizontal, 10)
        }
        .padding(.horizontal, 26)
    }
}

private struct VoicePage: View {
    var body: some View {
        VStack(spacing: 46) {
            TimelineView(.animation) { ctx in
                let t = ctx.date.timeIntervalSinceReferenceDate
                HStack(spacing: 7) {
                    ForEach(0..<13, id: \.self) { i in
                        let phase: Double = Double(i) * 0.55
                        let h: Double = 22 + 70 * abs(sin(t * 2.2 + phase)) * (0.45 + 0.55 * abs(cos(Double(i) * 0.4)))
                        Capsule().fill(Color.ember).frame(width: 8, height: h)
                    }
                }
                .frame(height: 100)
            }
            .accessibilityHidden(true)
            PageText(title: "Just say it.",
                     lede: "Tap Record and talk. Murmur writes down every word, gives it a title and files it away, right here on your iPhone.")
        }
    }
}

private struct OrganizePage: View {
    @State private var float = false
    static let peaks: [Float] = (0..<30).map { (i: Int) -> Float in
        let w: Double = abs(sin(Double(i) * 0.7))
        return Float(0.3 + 0.7 * w)
    }
    var body: some View {
        VStack(spacing: 40) {
            ZStack {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill").font(.system(size: 9, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 24, height: 24).background(Color.ember, in: .circle)
                        WaveformView(peaks: Self.peaks, bars: 18, tint: Color.ember.opacity(0.45))
                            .frame(height: 16)
                    }
                    Text("Call Mum about Sunday lunch, and bring the photos.")
                        .font(.display(19)).tracking(-0.3)
                        .foregroundStyle(Color(hex: 0x16171A))
                }
                .padding(18)
                .frame(width: 230)
                .background(.white, in: .rect(cornerRadius: 18, style: .continuous))
                .shadow(color: .black.opacity(0.12), radius: 24, y: 12)
                .rotationEffect(.degrees(-3))

                tag("Voice note", "waveform").offset(x: 95, y: -74).offset(y: float ? -4 : 4)
                tag("family", "number").offset(x: -100, y: -40).offset(y: float ? 5 : -3)
                tag("Sunday", "calendar").offset(x: 92, y: 58).offset(y: float ? -3 : 5)
                tag("photos", "number").offset(x: -78, y: 72).offset(y: float ? 4 : -4)
            }
            .frame(height: 200)
            .animation(.easeInOut(duration: 2.4).repeatForever(autoreverses: true), value: float)
            .onAppear { float = true }
            .accessibilityHidden(true)
            PageText(title: "No need to organize.\nIt’s done for you.",
                     lede: "No folders, no filing. Murmur names, tags and sorts everything you save, so you never have to.")
        }
    }

    private func tag(_ t: String, _ s: String) -> some View {
        HStack(spacing: 5) {
            Image(systemName: s).font(.system(size: 11, weight: .semibold))
            Text(t).font(.system(size: 14, weight: .medium))
        }
        .foregroundStyle(Color(hex: 0x16171A))
        .padding(.horizontal, 11).padding(.vertical, 7)
        .background(.white, in: .capsule)
        .shadow(color: .black.opacity(0.1), radius: 8, y: 3)
    }
}

private struct SearchPage: View {
    @State private var typed = ""
    private let word = "dentist"
    var body: some View {
        VStack(spacing: 34) {
            PageText(title: "To find it later,\njust search for it.",
                     lede: "Search for a word you said, a colour, a website or a day. Murmur even reads the words inside your photos.")
            VStack(spacing: 14) {
                HStack(spacing: 10) {
                    Chip(title: "Voice notes", symbol: "waveform")
                    Text(typed.isEmpty ? " " : typed)
                        .font(.display(30)).italic().tracking(-0.6)
                        .foregroundStyle(Color.ink)
                    Rectangle().fill(Color.ember).frame(width: 2, height: 30).opacity(typed.count < word.count ? 1 : 0)
                }
                .frame(height: 40)
                Rectangle().fill(Color.ink.opacity(0.15)).frame(height: 1)
            }
            .padding(.horizontal, 36)
            .accessibilityHidden(true)
        }
        .task {
            try? await Task.sleep(for: .seconds(0.5))
            for ch in word {
                typed.append(ch)
                try? await Task.sleep(for: .milliseconds(120))
            }
        }
    }
}

private struct QuietPage: View {
    @State private var on = false
    private let lines = ["ads", "feeds", "followers", "streaks", "noise"]
    var body: some View {
        VStack(spacing: 40) {
            LogoGlyph(size: 34)
            Headline("Enjoy the quiet", size: 46)
            VStack(spacing: 6) {
                ForEach(Array(lines.enumerated()), id: \.offset) { i, l in
                    Text("\(Text("No ").foregroundStyle(Color.ember))\(Text(l).foregroundStyle(Color(hex: 0x2B3146)))")
                        .font(.display(34))
                        .tracking(-0.9)
                        .opacity(on ? 1 : 0)
                        .offset(y: on ? 0 : 10)
                        .animation(.murmur.delay(0.15 + Double(i) * 0.09), value: on)
                }
            }
        }
        .onAppear { on = true }
    }
}

private struct ListenPage: View {
    var body: some View {
        VStack(spacing: 30) {
            LogoGlyph(size: 34)
            PageText(title: "Let Murmur\nlisten.",
                     lede: "Murmur needs your microphone to record, and speech recognition to write down what you say. Both happen on your iPhone, and nobody hears it but you.")
        }
    }
}
