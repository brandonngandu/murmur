import SwiftUI
import SwiftData

struct SearchToken: Identifiable, Hashable {
    let query: String
    let label: String
    let symbol: String
    var id: String { query }
}

struct SearchView: View {
    @Query(sort: \Item.created, order: .reverse) private var items: [Item]
    @Query private var spaces: [Space]
    @State private var text = ""
    @State private var tokens: [SearchToken] = []
    @FocusState private var searchFocused: Bool
    @Environment(AppModel.self) private var app
    @Namespace private var zoom

    private var fullQuery: String { (tokens.map(\.query) + [text]).joined(separator: " ") }
    private var results: [Item] {
        let q = SearchQuery.parse(fullQuery)
        return q.isEmpty ? [] : items.filter { q.matches($0, spaces: spaces) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if tokens.isEmpty && text.isEmpty {
                    suggestions.padding(.horizontal, Metric.margin + 4).padding(.top, 8)
                } else if results.isEmpty {
                    ContentUnavailableView.search(text: text.isEmpty ? tokens.map(\.label).joined(separator: ", ") : text)
                        .padding(.top, 60)
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        Text("\(results.count) \(results.count == 1 ? "card" : "cards")")
                            .font(Font.M.caption).foregroundStyle(.secondary).padding(.horizontal, Metric.margin + 4)
                        MasonryGrid(items: results, ns: zoom)
                    }
                    .padding(.top, 4)
                }
            }
            .background(Color.canvas)
            .navigationTitle("Search")
            .searchable(text: $text, tokens: $tokens, prompt: "Search my mind") { token in
                Label(token.label, systemImage: token.symbol)
            }
            .searchFocused($searchFocused)
            .onChange(of: app.focusSearch, initial: true) { _, want in
                guard want else { return }
                app.focusSearch = false
                Task { try? await Task.sleep(for: .seconds(0.35)); searchFocused = true }
            }
            .navigationDestination(for: Item.self) { item in
                DetailView(item: item).navigationTransition(.zoom(sourceID: item.id, in: zoom))
            }
            .animation(.murmur, value: fullQuery)
        }
    }

    private var suggestions: some View {
        let kinds = Set(items.map(\.kindRaw) + items.compactMap(\.subRaw))
        let colors = Set(items.flatMap(\.colorNames))
        var counts: [String: Int] = [:]
        items.forEach { $0.tags.forEach { counts[$0, default: 0] += 1 } }
        let topTags = counts.sorted { $0.value > $1.value }.prefix(14).map(\.key)

        return VStack(alignment: .leading, spacing: 26) {
            group("Quick") {
                chip(SearchToken(query: "is:important", label: "Important", symbol: "star"))
                chip(SearchToken(query: "is:todo", label: "To-do", symbol: "checklist"))
                chip(SearchToken(query: "today", label: "Today", symbol: "sun.max"))
                chip(SearchToken(query: "week", label: "This week", symbol: "calendar"))
                chip(SearchToken(query: "month", label: "This month", symbol: "calendar.badge.clock"))
            }
            group("Types") {
                ForEach(Kind.allCases.filter { kinds.contains($0.rawValue) }) { k in
                    chip(SearchToken(query: "type:\(k.rawValue)", label: k.label + "s", symbol: k.symbol))
                }
                ForEach(SubKind.allCases.filter { kinds.contains($0.rawValue) && $0 != .other }, id: \.self) { s in
                    chip(SearchToken(query: "type:\(s.rawValue)", label: s.label + "s", symbol: s.symbol))
                }
            }
            if !colors.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    SectionLabel("Colours")
                    HStack(spacing: 12) {
                        ForEach(ColorNamer.order.filter(colors.contains), id: \.self) { c in
                            Button { add(SearchToken(query: "color:\(c)", label: c.capitalized, symbol: "circle.fill")) } label: {
                                Circle().fill(Color(hex: ColorNamer.palette[c] ?? 0))
                                    .frame(width: 32, height: 32)
                                    .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
                            }
                            .accessibilityLabel(c)
                        }
                    }
                }
            }
            if !topTags.isEmpty {
                group("Tags") {
                    ForEach(topTags, id: \.self) { t in chip(SearchToken(query: "#\(t)", label: "#\(t)", symbol: "number")) }
                }
            }
            Text("Search reads titles, transcripts, notes, summaries, link pages and the text inside your photos.")
                .font(.footnote).foregroundStyle(.tertiary)
        }
        .padding(.bottom, 40)
    }

    private func group<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionLabel(title)
            FlowLayout(spacing: 8) { content() }
        }
    }

    private func chip(_ t: SearchToken) -> some View {
        Button { add(t) } label: {
            Chip(title: t.label, symbol: t.symbol)
        }
        .buttonStyle(.plain)
    }

    private func add(_ t: SearchToken) {
        withAnimation(.snappy) { if !tokens.contains(t) { tokens.append(t) } }
    }
}
