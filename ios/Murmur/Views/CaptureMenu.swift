import SwiftUI

/// The orange "what's on your mind?" screen behind the plus button.
/// A loose pile of cards, each one a way to put something into your mind. Voice comes first, in black.
struct CaptureMenu: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @State private var shown = false

    private struct Option: Identifiable {
        let id: String
        let title: String
        let symbol: String
        let dark: Bool
        let tilt: Double
    }

    private let options: [Option] = [
        .init(id: "voice", title: "Say it\nout loud", symbol: "mic", dark: true, tilt: -3.5),
        .init(id: "note", title: "I have\nan idea", symbol: "pencil.line", dark: false, tilt: 2.5),
        .init(id: "todo", title: "Things\nto do", symbol: "checklist", dark: false, tilt: 2),
        .init(id: "link", title: "Save a link\nfor later", symbol: "link", dark: false, tilt: -2.5),
        .init(id: "image", title: "Upload from\ncamera roll", symbol: "photo", dark: false, tilt: -1.5),
        .init(id: "quote", title: "Words worth\nkeeping", symbol: "quote.opening", dark: false, tilt: 3),
    ]

    var body: some View {
        ZStack {
            Color.ember.ignoresSafeArea()
            Grain(opacity: 0.35).ignoresSafeArea()

            VStack(spacing: 0) {
                TopBar {
                    Color.clear.frame(width: 44)
                } center: {
                    Text("murmur")
                        .font(.display(28, weight: .semibold)).italic()
                        .tracking(-0.9)
                        .foregroundStyle(.black.opacity(0.2))
                } trailing: {
                    Button { dismiss() } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.ember)
                            .frame(width: 64, height: 40)
                            .background(.black, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }

                Spacer(minLength: 12)

                Text("What’s on\nyour mind?")
                    .font(.display(54))
                    .tracking(-2)
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.black)
                    .opacity(shown ? 1 : 0)
                    .offset(y: shown ? 0 : 12)
                    .accessibilityAddTraits(.isHeader)

                Spacer(minLength: 20)

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 18), GridItem(.flexible(), spacing: 18)], spacing: 18) {
                    ForEach(Array(options.enumerated()), id: \.element.id) { i, o in
                        Button { choose(o.id) } label: { card(o) }
                            .buttonStyle(CardPressStyle())
                            .rotationEffect(.degrees(shown ? o.tilt : o.tilt * 3))
                            .offset(y: shown ? 0 : 340)
                            .opacity(shown ? 1 : 0)
                            .animation(.spring(response: 0.55, dampingFraction: 0.78).delay(0.05 + Double(i) * 0.045), value: shown)
                    }
                }
                .padding(.horizontal, 34)

                Spacer(minLength: 16)

                Text("Everything you save stays on this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.black.opacity(0.6))
                    .padding(.bottom, 8)
            }
        }
        .onAppear { withAnimation(.murmur) { shown = true } }
        .sensoryFeedback(.impact(weight: .light), trigger: shown) { _, new in new }
    }

    private func card(_ o: Option) -> some View {
        VStack(alignment: .leading) {
            Image(systemName: o.symbol)
                .font(.system(size: 21, weight: .regular))
            Spacer(minLength: 10)
            Text(o.title)
                .font(.display(21))
                .tracking(-0.4)
                .multilineTextAlignment(.leading)
                .lineLimit(2)
                .minimumScaleFactor(0.8)
        }
        .foregroundStyle(o.dark ? .white : .black)
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 118, alignment: .leading)
        .background(o.dark ? Color.black : Color.white, in: .rect(cornerRadius: 20, style: .continuous))
        .shadow(color: .black.opacity(0.14), radius: 14, y: 8)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(o.title.replacingOccurrences(of: "\n", with: " "))
    }

    private func choose(_ id: String) {
        dismiss()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.4))
            switch id {
            case "voice": app.showRecorder = true
            case "todo": app.composeChecklist = true; app.compose = .note
            case "link": app.compose = .link
            case "image": app.compose = .image
            case "quote": app.compose = .quote
            default: app.compose = .note
            }
        }
    }
}
