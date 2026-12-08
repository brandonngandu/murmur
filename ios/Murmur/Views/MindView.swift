import SwiftUI
import SwiftData

struct MindView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Item.created, order: .reverse) private var items: [Item]
    @Namespace private var zoom
    @State private var path: [Item] = []
    @State private var filter: MindFilter = .all

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    header
                    if items.isEmpty {
                        EmptyMind()
                    } else if shown.isEmpty {
                        Text("Nothing here yet.")
                            .font(Font.M.reading)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 80)
                    } else {
                        MasonryGrid(items: shown, ns: zoom, revealed: app.revealed)
                            .padding(.top, 18)
                    }
                }
                .padding(.bottom, 32)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas)
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Item.self) { item in
                DetailView(item: item)
                    .navigationTransition(.zoom(sourceID: item.id, in: zoom))
            }
        }
        .onChange(of: items.count, initial: true) {
            if let k = LaunchArgs.value("-open"), path.isEmpty, let it = items.first(where: { $0.kindRaw == k }) {
                Task { try? await Task.sleep(for: .seconds(0.6)); path = [it] }
            }
        }
    }

    private var shown: [Item] { items.filter(filter.matches) }

    private var header: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .center) {
                Text(Date.now.formatted(.dateTime.weekday(.wide).day().month(.wide)).uppercased())
                    .font(.footnote.weight(.semibold))
                    .tracking(0.6)
                    .foregroundStyle(.secondary)
                Spacer()
                Button { app.showSettings = true } label: {
                    Image(systemName: "ellipsis")
                        .font(.body.weight(.semibold))
                        .frame(width: 38, height: 38)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Settings")
            }
            .padding(.horizontal, Metric.margin + 4)

            // mymind's signature: the whole mind starts with a search.
            Button {
                app.focusSearch = true
                app.tab = .search
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    Text("Search my mind…")
                        .font(.system(size: 32, weight: .regular, design: .serif).italic())
                        .foregroundStyle(.tertiary)
                    Rectangle().fill(Color.primary.opacity(0.14)).frame(height: 1)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .padding(.horizontal, Metric.margin + 4)
            .accessibilityLabel("Search")

            if !items.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(MindFilter.allCases.filter { $0 == .all || items.contains(where: $0.matches) }) { f in
                            Button { withAnimation(.murmur) { filter = f } } label: {
                                Chip(title: f.label, symbol: f.symbol, selected: filter == f)
                            }
                            .buttonStyle(.plain)
                            .sensoryFeedback(.selection, trigger: filter)
                        }
                    }
                    .padding(.horizontal, Metric.margin)
                }
                .scrollClipDisabled()
            }
        }
        .padding(.top, 10)
    }
}

enum MindFilter: String, CaseIterable, Identifiable {
    case all, important, voice, note, link, image, quote
    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "Everything"
        case .important: "Important"
        case .voice: "Voice"
        case .note: "Notes"
        case .link: "Links"
        case .image: "Images"
        case .quote: "Quotes"
        }
    }

    var symbol: String? {
        switch self {
        case .all: nil
        case .important: "star.fill"
        case .voice: "waveform"
        case .note: "text.alignleft"
        case .link: "link"
        case .image: "photo"
        case .quote: "quote.opening"
        }
    }

    func matches(_ item: Item) -> Bool {
        switch self {
        case .all: true
        case .important: item.starred
        case .voice: item.kind == .voice
        case .note: item.kind == .note
        case .link: item.kind == .link
        case .image: item.kind == .image
        case .quote: item.kind == .quote
        }
    }
}

struct EmptyMind: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Your mind is quiet.")
                .font(.system(.title, design: .serif, weight: .medium))
            Text("Tap the microphone below and say whatever is on your mind. Murmur writes it down, names it and files it for you.")
                .font(Font.M.reading)
                .foregroundStyle(.secondary)
                .lineSpacing(3)
        }
        .padding(.horizontal, Metric.margin + 4)
        .padding(.top, 56)
        .frame(maxWidth: 520, alignment: .leading)
    }
}

/// Two balanced columns of cards, lazily loaded, each card a zoom-transition source.
struct MasonryGrid: View {
    let items: [Item]
    let ns: Namespace.ID
    var revealed = true

    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var app

    var body: some View {
        let cols = split(items)
        HStack(alignment: .top, spacing: Metric.gutter) {
            ForEach(0..<2, id: \.self) { c in
                LazyVStack(spacing: 18) {
                    ForEach(Array(cols[c].enumerated()), id: \.element.id) { idx, item in
                        NavigationLink(value: item) {
                            ItemCard(item: item)
                                .matchedTransitionSource(id: item.id, in: ns) { src in
                                    src.clipShape(.cardShape)
                                }
                        }
                        .buttonStyle(CardPressStyle())
                        .contextMenu { ItemMenu(item: item) } preview: {
                            ItemCard(item: item, large: true).frame(width: 300).padding(4)
                        }
                        .scrollTransition(.animated(.murmur)) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.97)
                                .opacity(phase.isIdentity ? 1 : 0.85)
                        }
                        .opacity(revealed ? 1 : 0)
                        .offset(y: revealed ? 0 : 36)
                        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(Double(min(idx * 2 + c, 12)) * 0.045), value: revealed)
                    }
                }
            }
        }
        .padding(.horizontal, Metric.margin)
        .animation(.murmur, value: items.map(\.id))
    }

    private func split(_ items: [Item]) -> [[Item]] {
        var cols: [[Item]] = [[], []]
        var h: [Double] = [0, 0]
        for item in items {
            let i = h[0] <= h[1] ? 0 : 1
            cols[i].append(item)
            h[i] += estimate(item) + 18
        }
        return cols
    }

    private func estimate(_ it: Item) -> Double {
        let w = 170.0
        let chars = Double(it.text.count)
        switch it.kind {
        case .image: return w / (it.imageAspect > 0 ? it.imageAspect : 1) + 22
        case .link: return (it.imageFile != nil ? w / max(it.imageAspect, 1.2) : 0) + 80 + 22
        case .voice: return 70 + min(chars / 22, 5) * 20 + (it.userTitle || it.summary != nil ? 40 : 0) + 22
        case .quote: return 60 + min(chars / 18, 9) * 26 + 22
        case .note: return 40 + min(Double(it.text.components(separatedBy: "\n").count) + chars / 26, 8) * 20 + 22
        }
    }
}

/// Gentle press-down, like Apple's own card grids.
struct CardPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy, value: configuration.isPressed)
    }
}

/// Long-press actions shared by every card.
struct ItemMenu: View {
    let item: Item
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var app

    var body: some View {
        Button(item.starred ? "Not Important" : "Important", systemImage: item.starred ? "star.slash" : "star") {
            withAnimation(.murmur) { item.starred.toggle() }
        }
        Button(item.done ? "Mark as Open" : "Mark as Done", systemImage: item.done ? "circle" : "checkmark.circle") {
            withAnimation(.murmur) { item.done.toggle() }
        }
        if let text = Actions.shareText(item) {
            ShareLink(item: text) { Label("Share", systemImage: "square.and.arrow.up") }
        }
        Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = Actions.shareText(item) }
        Divider()
        Button("Delete", systemImage: "trash", role: .destructive) {
            withAnimation(.murmur) { Actions.delete(item, in: context) }
            app.say("Deleted", symbol: "trash.fill")
        }
    }
}

enum Actions {
    static func delete(_ item: Item, in context: ModelContext) {
        Media.delete(item.audioFile)
        Media.delete(item.imageFile)
        context.delete(item)
        try? context.save()
    }

    static func shareText(_ item: Item) -> String? {
        var parts: [String] = []
        if !item.title.isEmpty, item.kind != .quote { parts.append(item.title) }
        switch item.kind {
        case .quote: parts.append("“\(item.text)”" + ((item.source ?? "").isEmpty ? "" : " — \(item.source!)"))
        default: if !item.text.isEmpty { parts.append(item.text) }
        }
        if let u = item.urlString { parts.append(u) }
        let s = parts.joined(separator: "\n\n")
        return s.isEmpty ? nil : s
    }
}
