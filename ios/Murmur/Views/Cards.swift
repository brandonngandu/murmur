import SwiftUI

/// One card on the wall. Its shape follows what it holds.
struct ItemCard: View {
    let item: Item
    var large = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            card
                .clipShape(.rect(cornerRadius: 18, style: .continuous))
                .overlay(alignment: .topTrailing) {
                    if item.starred {
                        Image(systemName: "star.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 26, height: 26)
                            .glassEffect(.regular.tint(.ember), in: .circle)
                            .padding(8)
                            .transition(.scale.combined(with: .opacity))
                    }
                }
                .cardShadow()
                .opacity(item.done ? 0.55 : 1)
            caption
        }
        .contentShape(.rect)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.kind.label). \(item.displayTitle)")
    }

    @ViewBuilder private var card: some View {
        switch item.kind {
        case .voice: voice
        case .image: image
        case .link: link
        case .quote: quote
        case .note: note
        }
    }

    @ViewBuilder private var caption: some View {
        switch item.kind {
        case .image, .link, .voice:
            HStack(spacing: 6) {
                if !item.enriched { ProgressView().controlSize(.mini) }
                if item.kind == .image, !item.colorHexes.isEmpty {
                    HStack(spacing: 3) {
                        ForEach(item.colorHexes.prefix(4), id: \.self) { Circle().fill(Color(hex: $0)).frame(width: 7, height: 7) }
                    }
                }
                Text(captionText).lineLimit(1)
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 4)
        default: EmptyView()
        }
    }

    private var captionText: String {
        switch item.kind {
        case .link: item.siteName ?? item.host
        case .image: item.title.isEmpty ? item.created.friendly : item.title
        default: item.created.friendly
        }
    }

    // MARK: kinds

    private var voice: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "play.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Color.ember, in: .circle)
                Spacer()
                Text(formatDuration(item.duration)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            WaveformView(peaks: item.peaks, bars: large ? 44 : 28).frame(height: 30)
            if item.userTitle || item.summary != nil {
                Text(item.displayTitle).font(.thought(.headline, weight: .semibold)).lineLimit(2)
            }
            Text(item.text.isEmpty ? "Voice note" : item.text)
                .font(.thought(.subheadline)).italic()
                .foregroundStyle(item.text.isEmpty ? .secondary : .primary)
                .lineLimit(large ? 14 : 6)
            if let s = item.summary {
                Text(s).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card)
    }

    private var image: some View {
        StoredImage(name: item.imageFile, aspect: item.imageAspect)
    }

    private var link: some View {
        VStack(alignment: .leading, spacing: 0) {
            if item.imageFile != nil {
                StoredImage(name: item.imageFile, aspect: max(item.imageAspect, 1.2))
                    .overlay {
                        if item.sub == .video {
                            Image(systemName: "play.fill")
                                .font(.title3)
                                .foregroundStyle(.white)
                                .frame(width: 50, height: 50)
                                .glassEffect(.regular, in: .circle)
                        }
                    }
                    .overlay(alignment: .topLeading) {
                        if let p = item.price {
                            Text(p).font(.footnote.weight(.semibold)).padding(.horizontal, 10).padding(.vertical, 5)
                                .glassEffect(.regular, in: .capsule).padding(8)
                        }
                    }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(item.displayTitle)
                    .font(item.imageFile == nil ? .thought(.title3, weight: .medium) : .subheadline.weight(.semibold))
                    .lineLimit(3)
                if item.imageFile == nil, let s = item.summary {
                    Text(s).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.card)
    }

    private var quote: some View {
        VStack(alignment: .leading, spacing: 10) {
            Image(systemName: "quote.opening").font(.title2.weight(.bold)).foregroundStyle(Color.ember)
            Text(item.text).font(.thought(large ? .title2 : .title3)).lineLimit(large ? 16 : 9)
            if let s = item.source, !s.isEmpty {
                Text("— " + s).font(.footnote).foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card)
    }

    private var note: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !item.title.isEmpty {
                Text(item.title).font(.thought(.headline, weight: .semibold)).lineLimit(2)
            }
            NoteBody(text: item.text, lineLimit: large ? 18 : 9)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.paper)
    }
}

/// Renders note text, drawing ☐ / ☑ lines as checkboxes.
struct NoteBody: View {
    let text: String
    var lineLimit = 9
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
                                .foregroundStyle(done ? Color.ember : .secondary)
                                .contentTransition(.symbolEffect(.replace))
                            Text(line.dropFirst().trimmingCharacters(in: .whitespaces))
                                .strikethrough(done)
                                .foregroundStyle(done ? .secondary : .primary)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    .buttonStyle(.plain)
                    .disabled(onToggle == nil)
                    .sensoryFeedback(.selection, trigger: done)
                } else if !line.isEmpty {
                    Text(line).foregroundStyle(.primary)
                }
            }
        }
        .font(.subheadline)
    }
}

/// An image from Murmur's media folder, loaded off the main thread.
struct StoredImage: View {
    let name: String?
    var aspect: Double = 0
    @State private var image: UIImage?

    var body: some View {
        Color.secondary.opacity(0.12)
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
                withAnimation(.easeOut(duration: 0.25)) { image = loaded }
            }
    }
}
