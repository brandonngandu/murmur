import SwiftUI
import SwiftData

struct SpacesView: View {
    @Environment(AppModel.self) private var app
    @Query(sort: \Space.created) private var spaces: [Space]
    @Query(sort: \Item.created, order: .reverse) private var items: [Item]
    @State private var editing: Space?
    @State private var creating = false
    @Namespace private var zoom

    private let columns = [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    Text("Spaces fill themselves. Give one a search like #recipe or type:video, and matching cards gather there.")
                        .font(.subheadline)
                        .foregroundStyle(Color.body)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .lineSpacing(2)
                        .padding(.horizontal, Metric.margin + 4)

                    LazyVGrid(columns: columns, spacing: 24) {
                        ForEach(spaces) { space in
                            NavigationLink(value: space) {
                                SpaceTile(space: space, items: items.filter { space.contains($0) })
                                    .matchedTransitionSource(id: space.id, in: zoom)
                            }
                            .buttonStyle(CardPressStyle())
                            .contextMenu {
                                Button("Edit", systemImage: "pencil") { editing = space }
                            }
                        }
                        Button { creating = true } label: { NewSpaceTile() }
                            .buttonStyle(CardPressStyle())
                    }
                    .padding(.horizontal, Metric.margin)
                }
                .padding(.top, 4)
                .padding(.bottom, 30)
            }
            .background(Color.canvas)
            .safeAreaInset(edge: .top, spacing: 0) {
                TopBar {
                    Button { app.showSettings = true } label: {
                        Image(systemName: "gearshape")
                            .font(.system(size: 17))
                            .foregroundStyle(Color.ink.opacity(0.6))
                            .frame(width: 44, height: 44)
                            .background(Color.card, in: .circle)
                            .shadow(color: .black.opacity(0.06), radius: 8, y: 2)
                    }
                    .buttonStyle(CardPressStyle())
                    .accessibilityLabel("Settings")
                } center: {
                    Text("Spaces").font(.display(28)).tracking(-0.8)
                } trailing: {
                    Button { creating = true } label: { PlusCircle() }
                        .buttonStyle(CardPressStyle())
                        .accessibilityLabel("New Space")
                }
                .background(Color.canvas.ignoresSafeArea(edges: .top))
            }
            .safeAreaInset(edge: .bottom, spacing: 0) { MurmurTabBar() }
            .toolbarVisibility(.hidden, for: .navigationBar)
            .navigationDestination(for: Space.self) { space in
                SpaceDetail(space: space)
                    .navigationTransition(.zoom(sourceID: space.id, in: zoom))
            }
            .sheet(isPresented: $creating) { SpaceEditor(space: nil) }
            .sheet(item: $editing) { SpaceEditor(space: $0) }
        }
    }
}

struct SpaceTile: View {
    let space: Space
    let items: [Item]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            let shown = Array(items.prefix(4))
            Grid(horizontalSpacing: 3, verticalSpacing: 3) {
                GridRow { cell(shown, 0); cell(shown, 1) }
                GridRow { cell(shown, 2); cell(shown, 3) }
            }
            .padding(4)
            .aspectRatio(1, contentMode: .fit)
            .cardSurface(.card)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Image(systemName: space.symbol).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    Text(space.name).font(Font.M.cardTitle).lineLimit(1)
                }
                Text("\(items.count) \(items.count == 1 ? "card" : "cards")\(space.query.isEmpty ? "" : "  ·  Smart")")
                    .font(Font.M.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
    }

    @ViewBuilder private func cell(_ shown: [Item], _ i: Int) -> some View {
        let shape = RoundedRectangle(cornerRadius: 16, style: .continuous)
        ZStack {
            Color.fill.opacity(0.6)
            if i < shown.count {
                let it = shown[i]
                if it.imageFile != nil {
                    StoredImage(name: it.imageFile, aspect: 1)
                } else if it.kind == .voice {
                    WaveformView(peaks: it.peaks, bars: 10, tint: .ember).padding(12)
                } else {
                    Text(it.displayTitle)
                        .font(.thought(.caption))
                        .foregroundStyle(.primary)
                        .padding(8)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
        .clipShape(shape)
    }
}

struct NewSpaceTile: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RoundedRectangle.cardShape
                .strokeBorder(Color.primary.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                .aspectRatio(1, contentMode: .fit)
                .overlay { Image(systemName: "plus").font(.system(size: 26, weight: .light)).foregroundStyle(.secondary) }
            VStack(alignment: .leading, spacing: 2) {
                Text("New Space").font(Font.M.cardTitle)
                Text("Smart or hand-picked").font(Font.M.caption).foregroundStyle(.secondary)
            }
            .padding(.horizontal, 4)
        }
    }
}

struct SpaceDetail: View {
    let space: Space
    @Query(sort: \Item.created, order: .reverse) private var items: [Item]
    @Environment(AppModel.self) private var app
    @State private var editing = false
    @Namespace private var zoom

    var body: some View {
        let list = items.filter { space.contains($0) }
        ScrollView {
            if list.isEmpty {
                ContentUnavailableView {
                    Label("Nothing here yet", systemImage: space.symbol)
                } description: {
                    Text(space.query.isEmpty ? "Open any card and add it to \(space.name)." : "Cards matching “\(space.query)” will appear here.")
                }
                .padding(.top, 80)
            } else {
                MasonryGrid(items: list, ns: zoom).padding(.top, 8)
            }
        }
        .background(Color.canvas)
        .navigationTitle(space.name)
        .navigationSubtitle(space.query.isEmpty ? "\(list.count) cards" : "Smart · \(space.query)")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Edit", systemImage: "slider.horizontal.3") { editing = true }
            }
        }
        .navigationDestination(for: Item.self) { item in
            DetailView(item: item).navigationTransition(.zoom(sourceID: item.id, in: zoom))
        }
        .sheet(isPresented: $editing) { SpaceEditor(space: space) }
    }
}

struct SpaceEditor: View {
    let space: Space?
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var items: [Item]
    @State private var name = ""
    @State private var query = ""
    @State private var symbol = "square.stack"
    @State private var confirmDelete = false

    private let ideas: [(String, String, String)] = [
        ("To-do", "is:todo", "checklist"), ("Important", "is:important", "star"), ("Voice notes", "type:voice", "waveform"),
        ("Reading list", "type:article", "book"), ("Watch later", "type:video", "play.rectangle"), ("Wishlist", "type:product", "bag"),
        ("Recipes", "#recipe", "fork.knife"), ("Ideas", "#idea", "lightbulb"), ("Work", "#work", "briefcase"), ("Inspiration", "type:image", "photo"),
    ]
    private let symbols = ["square.stack", "star", "heart", "lightbulb", "briefcase", "book", "fork.knife", "airplane", "bag", "music.note", "leaf", "house", "figure.run", "paintpalette", "checklist", "waveform"]

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $name).font(.system(.title3, design: .serif, weight: .semibold))
                    TextField("Fill with a search, e.g. #recipe", text: $query)
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                } footer: {
                    Text(query.isEmpty ? "Leave the search empty to add cards by hand." :
                         "\(items.filter { SearchQuery.parse(query).matches($0, spaces: []) }.count) cards match now. New ones will join automatically.")
                }
                Section("Icon") {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 6), spacing: 12) {
                        ForEach(symbols, id: \.self) { s in
                            Button { symbol = s } label: {
                                Image(systemName: s).font(.title3).frame(width: 44, height: 44)
                                    .foregroundStyle(symbol == s ? Color(uiColor: .systemBackground) : Color.primary)
                                    .background(symbol == s ? Color.ink : Color.fill, in: .circle)
                            }
                            .buttonStyle(.plain)
                            .sensoryFeedback(.selection, trigger: symbol)
                        }
                    }
                    .padding(.vertical, 4)
                }
                if space == nil {
                    Section("Starters") {
                        ForEach(ideas, id: \.0) { idea in
                            Button {
                                name = idea.0; query = idea.1; symbol = idea.2
                            } label: {
                                Label { Text(idea.0); Text(idea.1).foregroundStyle(.secondary) } icon: { Image(systemName: idea.2) }
                            }
                            .tint(.primary)
                        }
                    }
                } else {
                    Section {
                        Button("Delete Space", role: .destructive) { confirmDelete = true }
                    } footer: { Text("Cards stay in your mind.") }
                }
            }
            .navigationTitle(space == nil ? "New Space" : "Edit Space")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }.disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .confirmationDialog("Delete this space?", isPresented: $confirmDelete) {
                Button("Delete Space", role: .destructive) {
                    if let space { context.delete(space); try? context.save() }
                    dismiss()
                }
            }
            .onAppear {
                if let space { name = space.name; query = space.query; symbol = space.symbol }
            }
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces), q = query.trimmingCharacters(in: .whitespaces)
        if let space { space.name = n; space.query = q; space.symbol = symbol }
        else { context.insert(Space(name: n, query: q, symbol: symbol)) }
        try? context.save()
        dismiss()
    }
}
