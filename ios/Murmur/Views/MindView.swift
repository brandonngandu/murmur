import SwiftUI
import SwiftData

struct MindView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Item.created, order: .reverse) private var items: [Item]
    @Query private var spaces: [Space]
    @Namespace private var zoom
    @State private var path: [Item] = []
    @State private var query = ""
    @State private var filters: Set<MindFilter> = []
    @FocusState private var searchFocused: Bool
    @AppStorage("setupDismissed") private var setupDismissed = false

    private var isFiltering: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty || !filters.isEmpty }

    private var shown: [Item] {
        guard isFiltering else { return items }
        let q = SearchQuery.parse(query)
        return items.filter { item in
            filters.allSatisfy { $0.matches(item) } && (q.isEmpty || q.matches(item, spaces: spaces))
        }
    }

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                if items.isEmpty {
                    EmptyMind()
                } else if shown.isEmpty {
                    VStack(spacing: 8) {
                        Text("Nothing found").font(.display(28)).tracking(-0.8)
                        Text("Try a word you said, a colour, a website or #tag.")
                            .font(.subheadline).foregroundStyle(Color.body)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.top, 90)
                } else {
                    MasonryGrid(items: shown, ns: zoom, revealed: app.revealed)
                        .padding(.top, 6)
                        .padding(.bottom, 24)
                }
            }
            .scrollDismissesKeyboard(.immediately)
            .background(Color.canvas)
            .safeAreaInset(edge: .top, spacing: 0) { topBar }
            .safeAreaInset(edge: .bottom, spacing: 0) { bottom }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Item.self) { item in
                DetailView(item: item)
                    .navigationTransition(.zoom(sourceID: item.id, in: zoom))
            }
            .animation(.murmur, value: searchFocused)
            .animation(.murmur, value: filters)
        }
        .onChange(of: items.count, initial: true) {
            if let k = LaunchArgs.value("-open"), path.isEmpty, let it = items.first(where: { $0.kindRaw == k }) {
                Task { try? await Task.sleep(for: .seconds(0.6)); path = [it] }
            }
        }
        .onAppear {
            if let q = LaunchArgs.value("-search") {
                Task { try? await Task.sleep(for: .seconds(0.8)); searchFocused = true; query = q == "-" ? "" : q }
            }
        }
        .onChange(of: searchFocused) { _, f in app.searching = f }
    }

    // MARK: Top

    private var topBar: some View {
        TopBar {
            Button { app.showRecorder = true } label: { PillLabel(title: "Record", symbol: "waveform") }
                .buttonStyle(CardPressStyle())
                .accessibilityLabel("Record a voice note")
        } center: {
            Button { app.showSettings = true } label: { Wordmark() }
                .buttonStyle(.plain)
                .accessibilityLabel("Settings")
        } trailing: {
            Button { app.showCapture = true } label: { PlusCircle() }
                .buttonStyle(CardPressStyle())
                .accessibilityLabel("Add to your mind")
        }
        .padding(.bottom, 6)
        .background {
            LinearGradient(colors: [Color.canvas, Color.canvas.opacity(0.92), Color.canvas.opacity(0)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea(edges: .top)
        }
    }

    // MARK: Bottom

    private var bottom: some View {
        VStack(spacing: 12) {
            if showSetup && !searchFocused && !isFiltering {
                SetupCard(dismissed: $setupDismissed)
                    .padding(.horizontal, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if searchFocused || !filters.isEmpty { filterChips.transition(.move(edge: .bottom).combined(with: .opacity)) }
            searchPill.padding(.horizontal, 14)
            if !searchFocused { MurmurTabBar().transition(.move(edge: .bottom)) }
        }
        .padding(.top, 8)
        .padding(.bottom, searchFocused ? 8 : 0)
    }

    private var searchPill: some View {
        HStack(spacing: 8) {
            TextField("", text: $query,
                      prompt: Text("Search my mind…").font(.display(24)).italic().foregroundStyle(Color.ink.opacity(0.34)))
                .font(.display(22))
                .tracking(-0.4)
                .focused($searchFocused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityLabel("Search my mind")

            if searchFocused || isFiltering {
                Button {
                    query = ""
                    filters = []
                    searchFocused = false
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.ink.opacity(0.6))
                        .frame(width: 42, height: 42)
                        .background(Color.card, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close search")
            } else {
                Button { app.compose = .note } label: {
                    Image(systemName: "pencil.line")
                        .font(.system(size: 17, weight: .regular))
                        .foregroundStyle(Color.ink.opacity(0.65))
                        .frame(width: 42, height: 42)
                        .background(Color.card, in: .circle)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Write a note")
            }
        }
        .padding(.leading, 22)
        .padding(.trailing, 8)
        .frame(height: 60)
        .glassEffect(.regular.interactive(), in: .capsule)
        .shadow(color: .black.opacity(0.08), radius: 18, y: 6)
    }

    private var filterChips: some View {
        let available = MindFilter.allCases.filter { $0 != .all && items.contains(where: $0.matches) }
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(available) { f in
                    let on = filters.contains(f)
                    Button {
                        if on { filters.remove(f) } else { filters.insert(f) }
                    } label: {
                        HStack(spacing: 7) {
                            if let s = f.symbol { Image(systemName: s).font(.system(size: 15)) }
                            Text(f.label).font(.system(size: 17))
                        }
                        .foregroundStyle(on ? Color.white : Color.ink.opacity(0.75))
                        .padding(.horizontal, 16)
                        .frame(height: 44)
                        .background(on ? Color.ember : Color.card, in: .capsule)
                    }
                    .buttonStyle(.plain)
                    .sensoryFeedback(.selection, trigger: on)
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollClipDisabled()
    }

    private var showSetup: Bool {
        guard !setupDismissed, !LaunchArgs.has("-demo") || LaunchArgs.has("-setup") else { return false }
        return !SetupCard.steps(items: items, spaces: spaces).allSatisfy(\.done)
    }
}

/// "Getting to know Murmur": the first few things worth doing, ticked off as you do them.
struct SetupCard: View {
    @Binding var dismissed: Bool
    @Environment(AppModel.self) private var app
    @Query private var items: [Item]
    @Query private var spaces: [Space]

    struct Step: Identifiable { let id: Int; let title: String; let done: Bool }

    static func steps(items: [Item], spaces: [Space]) -> [Step] {
        [
            Step(id: 0, title: "Record your first thought", done: items.contains { $0.kind == .voice }),
            Step(id: 1, title: "Save a note, link or photo", done: items.contains { $0.kind != .voice }),
            Step(id: 2, title: "Make a space of your own", done: !spaces.isEmpty),
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("Getting to know Murmur")
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Color.ink.opacity(0.8))
                Spacer()
                Button { withAnimation(.murmur) { dismissed = true } } label: {
                    Image(systemName: "xmark").font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
                        .frame(width: 30, height: 30)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Hide")
            }
            ForEach(Self.steps(items: items, spaces: spaces)) { step in
                Button { act(step.id) } label: {
                    HStack(spacing: 12) {
                        Image(systemName: step.done ? "checkmark.circle.fill" : "circle")
                            .font(.system(size: 24, weight: .light))
                            .foregroundStyle(step.done ? Color.ember : Color.ink.opacity(0.25))
                        Text(step.title)
                            .font(.system(size: 17))
                            .strikethrough(step.done)
                            .foregroundStyle(step.done ? Color.ink.opacity(0.3) : Color.ink.opacity(0.8))
                        Spacer()
                        if !step.done {
                            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Color.ember)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .disabled(step.done)
            }
        }
        .padding(18)
        .background(Color.card, in: .rect(cornerRadius: 22, style: .continuous))
        .shadow(color: .black.opacity(0.1), radius: 24, y: 8)
    }

    private func act(_ id: Int) {
        switch id {
        case 0: app.showRecorder = true
        case 1: app.showCapture = true
        default: app.tab = .spaces
        }
    }
}

enum MindFilter: String, CaseIterable, Identifiable {
    case all, important, todo, voice, note, link, image, quote
    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: "Everything"
        case .important: "Important"
        case .todo: "To-do"
        case .voice: "Voice notes"
        case .note: "Notes"
        case .link: "Links"
        case .image: "Images"
        case .quote: "Quotes"
        }
    }

    var symbol: String? {
        switch self {
        case .all: nil
        case .important: "star"
        case .todo: "checklist"
        case .voice: "waveform"
        case .note: "note.text"
        case .link: "link"
        case .image: "photo"
        case .quote: "quote.opening"
        }
    }

    func matches(_ item: Item) -> Bool {
        switch self {
        case .all: true
        case .important: item.starred
        case .todo: !item.done && (item.text.contains("☐") || item.tags.contains("todo"))
        case .voice: item.kind == .voice
        case .note: item.kind == .note
        case .link: item.kind == .link
        case .image: item.kind == .image
        case .quote: item.kind == .quote
        }
    }
}

struct EmptyMind: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        VStack(spacing: 18) {
            LogoGlyph(size: 40)
            Headline("Your mind\nis quiet.", size: 40)
            Lede("Tap Record and say whatever is on your mind. Murmur writes it down, names it and files it for you.")
            Button { app.showRecorder = true } label: { PillLabel(title: "Record a thought", symbol: "waveform") }
                .buttonStyle(CardPressStyle())
                .padding(.top, 6)
        }
        .padding(.horizontal, 32)
        .padding(.top, 70)
        .frame(maxWidth: 520)
        .frame(maxWidth: .infinity)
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
        case .link: return it.imageFile != nil ? w / max(it.imageAspect, 0.8) + 26 : 130 + 26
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
