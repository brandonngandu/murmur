import SwiftUI
import SwiftData

struct MindView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Item.created, order: .reverse) private var items: [Item]
    @Namespace private var zoom
    @State private var path: [Item] = []

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if items.isEmpty {
                    EmptyMind()
                } else {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(greeting)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 20)
                        MasonryGrid(items: items, ns: zoom, revealed: app.revealed)
                    }
                    .padding(.bottom, 24)
                }
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Color.canvas)
            .navigationTitle("Mind")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Settings", systemImage: "gearshape") { app.showSettings = true }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Add", systemImage: "plus") { app.showAdd = true }
                }
            }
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

    private var greeting: String {
        let h = Calendar.current.component(.hour, from: .now)
        let part = h < 5 ? "Late night" : h < 12 ? "Good morning" : h < 18 ? "Good afternoon" : "Good evening"
        let today = items.filter { Calendar.current.isDateInToday($0.created) }.count
        return today == 0 ? "\(part). \(items.count) things in your mind." : "\(part). \(today) new today, \(items.count) in all."
    }
}

struct EmptyMind: View {
    @Environment(AppModel.self) private var app
    @State private var pulse = false

    var body: some View {
        VStack(spacing: 18) {
            Image(systemName: "waveform")
                .font(.system(size: 54, weight: .medium))
                .foregroundStyle(Color.ember.gradient)
                .symbolEffect(.variableColor.iterative, options: .repeating, isActive: pulse)
                .padding(.bottom, 4)
            Text("Your mind is quiet")
                .font(.thought(.title, weight: .medium))
            Text("Tap Record a thought and say what’s on your mind. Save notes, links, quotes and photos with the plus button.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                app.showRecorder = true
            } label: {
                Label("Record a thought", systemImage: "mic.fill").padding(.horizontal, 8).padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            .controlSize(.large)
            .padding(.top, 6)
        }
        .padding(32)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
        .onAppear { pulse = true }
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
        HStack(alignment: .top, spacing: 12) {
            ForEach(0..<2, id: \.self) { c in
                LazyVStack(spacing: 16) {
                    ForEach(Array(cols[c].enumerated()), id: \.element.id) { idx, item in
                        NavigationLink(value: item) {
                            ItemCard(item: item)
                                .matchedTransitionSource(id: item.id, in: ns) { src in
                                    src.clipShape(.rect(cornerRadius: 18, style: .continuous))
                                }
                        }
                        .buttonStyle(CardPressStyle())
                        .contextMenu { ItemMenu(item: item) } preview: {
                            ItemCard(item: item, large: true).frame(width: 300).padding(4)
                        }
                        .scrollTransition(.animated(.murmur)) { content, phase in
                            content
                                .scaleEffect(phase.isIdentity ? 1 : 0.94)
                                .opacity(phase.isIdentity ? 1 : 0.65)
                        }
                        .opacity(revealed ? 1 : 0)
                        .offset(y: revealed ? 0 : 36)
                        .animation(.spring(response: 0.6, dampingFraction: 0.8).delay(Double(min(idx * 2 + c, 12)) * 0.045), value: revealed)
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .animation(.murmur, value: items.map(\.id))
    }

    private func split(_ items: [Item]) -> [[Item]] {
        var cols: [[Item]] = [[], []]
        var h: [Double] = [0, 0]
        for item in items {
            let i = h[0] <= h[1] ? 0 : 1
            cols[i].append(item)
            h[i] += estimate(item) + 16
        }
        return cols
    }

    private func estimate(_ it: Item) -> Double {
        let w = 170.0
        let chars = Double(it.text.count)
        switch it.kind {
        case .image: return w / (it.imageAspect > 0 ? it.imageAspect : 1) + 22
        case .link: return (it.imageFile != nil ? w / max(it.imageAspect, 1.2) : 0) + 80 + 22
        case .voice: return 120 + min(chars / 22, 6) * 20 + (it.summary != nil ? 50 : 0) + 22
        case .quote: return 70 + min(chars / 18, 9) * 26
        case .note: return 50 + min(Double(it.text.components(separatedBy: "\n").count) + chars / 26, 9) * 20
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
            app.say("Deleted")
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
