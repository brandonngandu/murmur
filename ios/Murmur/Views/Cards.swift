import SwiftUI

/// One card on the wall. Its shape follows what it holds; the chrome around it stays the same.
/// Images bleed to the edge. Words sit on paper in New York. A quiet caption underneath says where it came from.
struct ItemCard: View {
    let item: Item
    var large = false

    var body: some View {
        VStack(spacing: 8) {
            surface
                .opacity(item.done ? 0.5 : 1)
            caption
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.kind.label). \(item.displayTitle)")
        .accessibilityValue(item.starred ? "Important" : "")
    }

    @ViewBuilder private var surface: some View {
        switch item.kind {
        case .voice: voice.cardSurface(.paper)
        case .note: note.cardSurface(.paper)
        case .quote: quote.cardSurface(.card)
        case .link: link.cardSurface(.card)
        case .image: StoredImage(name: item.imageFile, aspect: item.imageAspect).cardSurface(.fill)
        }
    }

    @ViewBuilder private var caption: some View {
        let text = captionText
        if !text.isEmpty || item.starred || !item.enriched || item.done {
            HStack(spacing: 5) {
                if item.starred {
                    Image(systemName: "star.fill").font(.system(size: 10)).foregroundStyle(Color.ember)
                }
                if !item.enriched {
                    Image(systemName: "sparkle")
                        .font(.system(size: 10))
                        .foregroundStyle(Color.ember)
                        .symbolEffect(.pulse, options: .repeating)
                }
                if item.done { Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold)) }
                Text(text).lineLimit(1)
            }
            .font(.system(size: 14))
            .foregroundStyle(Color.ink.opacity(0.38))
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 4)
        }
    }

    private var captionText: String {
        switch item.kind {
        case .link: return item.siteName ?? item.host
        case .image: return item.title
        case .quote: return item.source ?? ""
        case .voice: return item.created.friendly
        case .note: return ""
        }
    }

    // MARK: Kinds

    private var voice: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 28, height: 28)
                    .background(Color.ember, in: .circle)
                WaveformView(peaks: item.peaks, bars: large ? 40 : 22, tint: Color.ember.opacity(0.45))
                    .frame(height: 20)
                Text(formatDuration(item.duration))
                    .font(.system(size: 12, weight: .medium).monospacedDigit())
                    .foregroundStyle(Color.ink.opacity(0.4))
            }
            if item.userTitle || item.summary != nil {
                Text(item.displayTitle)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
            }
            if !item.text.isEmpty {
                Text(item.text)
                    .font(.system(size: 15))
                    .lineSpacing(2)
                    .foregroundStyle(Color.body)
                    .lineLimit(large ? 14 : 5)
            } else if !(item.userTitle || item.summary != nil) {
                Text("Voice note").font(.system(size: 15)).foregroundStyle(Color.body)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !item.title.isEmpty {
                Text(item.title)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.ink)
                    .lineLimit(2)
            }
            NoteBody(text: item.text, lineLimit: large ? 18 : 8)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var quote: some View {
        VStack(spacing: 6) {
            Text("“")
                .font(.display(30))
                .foregroundStyle(Color.ink.opacity(0.35))
                .frame(height: 16)
            Text(item.text)
                .font(.display(large ? 24 : 17))
                .tracking(-0.2)
                .lineSpacing(2)
                .multilineTextAlignment(.center)
                .foregroundStyle(Color.ink)
                .lineLimit(large ? 16 : 9)
            Text("”")
                .font(.display(30))
                .foregroundStyle(Color.ink.opacity(0.35))
                .frame(height: 16)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 20)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder private var link: some View {
        if item.imageFile != nil {
            StoredImage(name: item.imageFile, aspect: max(item.imageAspect, 0.8))
                .overlay {
                    if item.sub == .video {
                        Image(systemName: "play.fill")
                            .font(.system(size: 20))
                            .foregroundStyle(.white)
                            .frame(width: 52, height: 52)
                            .glassEffect(.regular, in: .circle)
                    }
                }
                .overlay(alignment: .topLeading) { sourceBadge }
                .overlay(alignment: .bottomLeading) {
                    if let p = item.price {
                        Text(p).font(.caption.weight(.semibold))
                            .padding(.horizontal, 9).padding(.vertical, 5)
                            .background(Color.card, in: .capsule)
                            .padding(10)
                    }
                }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text(item.displayTitle)
                    .font(.display(20))
                    .tracking(-0.4)
                    .foregroundStyle(Color.ink)
                    .lineLimit(4)
                if let s = item.summary {
                    Text(s).font(.system(size: 14)).foregroundStyle(Color.body).lineLimit(3)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// The small white circle in the corner that says where a card came from.
    private var sourceBadge: some View {
        Image(systemName: item.sub?.symbol ?? "link")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(Color.ink.opacity(0.7))
            .frame(width: 30, height: 30)
            .background(.white.opacity(0.92), in: .circle)
            .padding(10)
            .accessibilityHidden(true)
    }
}

/// Renders note text, drawing ☐ / ☑ lines as checkboxes.
struct NoteBody: View {
    let text: String
    var lineLimit = 8
    var font: Font = .system(size: 15)
    var onToggle: ((Int) -> Void)?

    var body: some View {
        let lines = text.components(separatedBy: "\n")
        VStack(alignment: .leading, spacing: 5) {
            ForEach(Array(lines.prefix(lineLimit).enumerated()), id: \.offset) { i, line in
                if line.hasPrefix("☐") || line.hasPrefix("☑") {
                    let done = line.hasPrefix("☑")
                    Button { onToggle?(i) } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Image(systemName: done ? "checkmark.circle.fill" : "circle")
                                .font(.system(size: 15))
                                .foregroundStyle(done ? Color.ember : Color.secondary)
                                .contentTransition(.symbolEffect(.replace))
                            Text(line.dropFirst().trimmingCharacters(in: .whitespaces))
                                .strikethrough(done, color: .secondary)
                                .foregroundStyle(done ? Color.ink.opacity(0.35) : Color.body)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(onToggle == nil)
                    .sensoryFeedback(.selection, trigger: done)
                } else if !line.isEmpty {
                    Text(line).foregroundStyle(Color.body).lineSpacing(2)
                }
            }
        }
        .font(font)
    }
}

/// An image from Murmur's media folder, loaded off the main thread.
struct StoredImage: View {
    let name: String?
    var aspect: Double = 0
    @State private var image: UIImage?

    var body: some View {
        Color.fill
            .aspectRatio(aspect > 0 ? aspect : 1, contentMode: .fit)
            .overlay {
                if let image {
                    Image(uiImage: image).resizable().scaledToFill()
                        .transition(.opacity)
                }
            }
            .clipped()
            .task(id: name) {
                guard let name else { return }
                let loaded = await Task.detached(priority: .userInitiated) { Media.image(name) }.value
                withAnimation(.easeOut(duration: 0.3)) { image = loaded }
            }
    }
}
