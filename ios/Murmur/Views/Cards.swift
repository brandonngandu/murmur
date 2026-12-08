import SwiftUI

/// One card on the wall. Its shape follows what it holds; the chrome around it stays the same.
/// Images bleed to the edge. Words sit on paper in New York. A quiet caption underneath says where it came from.
struct ItemCard: View {
    let item: Item
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            surface
                .overlay(alignment: .topTrailing) { if item.starred { importantMark } }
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

    private var importantMark: some View {
        Image(systemName: "star.fill")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(.white)
            .frame(width: 20, height: 20)
            .background(Color.ember, in: .circle)
            .padding(10)
            .transition(.scale.combined(with: .opacity))
            .accessibilityHidden(true)
    }

    private var caption: some View {
        HStack(spacing: 5) {
            if !item.enriched {
                Image(systemName: "sparkle")
                    .foregroundStyle(Color.ember)
                    .symbolEffect(.pulse, options: .repeating)
            }
            if item.done { Image(systemName: "checkmark") }
            if item.kind == .image, !item.colorHexes.isEmpty {
                HStack(spacing: 3) {
                    ForEach(item.colorHexes.prefix(4), id: \.self) { Circle().fill(Color(hex: $0)).frame(width: 7, height: 7) }
                }
            }
            Text(captionText).lineLimit(1)
        }
        .font(Font.M.caption)
        .foregroundStyle(.secondary)
        .padding(.horizontal, 4)
    }

    private var captionText: String {
        switch item.kind {
        case .link: return item.siteName ?? item.host
        case .image: return item.title.isEmpty ? item.created.friendly : item.title
        case .quote: return (item.source ?? "").isEmpty ? item.created.friendly : item.source!
        default: return item.created.friendly
        }
    }

    // MARK: Kinds

    private var voice: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "play.fill")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 26, height: 26)
                    .background(Color.ember, in: .circle)
                WaveformView(peaks: item.peaks, bars: large ? 40 : 22, tint: .primary.opacity(0.28))
                    .frame(height: 20)
                Text(formatDuration(item.duration))
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            if item.userTitle || item.summary != nil {
                Text(item.displayTitle)
                    .font(Font.M.cardTitle)
                    .lineLimit(2)
            }
            if !item.text.isEmpty {
                Text(item.text)
                    .font(Font.M.cardBody)
                    .lineSpacing(2)
                    .foregroundStyle(item.userTitle || item.summary != nil ? .secondary : .primary)
                    .lineLimit(large ? 14 : 5)
            } else if !(item.userTitle || item.summary != nil) {
                Text("Voice note")
                    .font(Font.M.cardTitle)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(Metric.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 6) {
            if !item.title.isEmpty {
                Text(item.title).font(Font.M.cardTitle).lineLimit(2)
            }
            NoteBody(text: item.text, lineLimit: large ? 18 : 8)
        }
        .padding(Metric.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var quote: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("“")
                .font(.system(size: 44, weight: .regular, design: .serif))
                .foregroundStyle(Color.ember)
                .frame(height: 26, alignment: .top)
                .accessibilityHidden(true)
            Text(item.text)
                .font(large ? .system(.title2, design: .serif).italic() : Font.M.quote)
                .lineSpacing(3)
                .lineLimit(large ? 16 : 9)
        }
        .padding(.horizontal, Metric.cardPadding + 2)
        .padding(.vertical, Metric.cardPadding + 2)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var link: some View {
        VStack(alignment: .leading, spacing: 0) {
            if item.imageFile != nil {
                StoredImage(name: item.imageFile, aspect: max(item.imageAspect, 1.2))
                    .overlay {
                        if item.sub == .video {
                            Image(systemName: "play.fill")
                                .font(.body)
                                .foregroundStyle(.white)
                                .frame(width: 44, height: 44)
                                .glassEffect(.regular, in: .circle)
                        }
                    }
                    .overlay(alignment: .bottomLeading) {
                        if let p = item.price {
                            Text(p).font(.caption.weight(.semibold))
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .glassEffect(.regular, in: .capsule)
                                .padding(8)
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 5) {
                Text(item.displayTitle)
                    .font(item.imageFile == nil ? .system(.title3, design: .serif, weight: .medium) : Font.M.cardTitle)
                    .lineLimit(item.imageFile == nil ? 4 : 2)
                if item.imageFile == nil, let s = item.summary {
                    Text(s).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                }
            }
            .padding(Metric.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// Renders note text, drawing ☐ / ☑ lines as checkboxes.
struct NoteBody: View {
    let text: String
    var lineLimit = 8
    var font: Font = Font.M.cardBody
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
                                .foregroundStyle(done ? .secondary : .primary)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(onToggle == nil)
                    .sensoryFeedback(.selection, trigger: done)
                } else if !line.isEmpty {
                    Text(line).foregroundStyle(.primary).lineSpacing(2)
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
