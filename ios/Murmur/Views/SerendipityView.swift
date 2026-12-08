import SwiftUI
import SwiftData

/// One forgotten card at a time. Swipe right to keep it close, left to see it again another day.
/// Nothing is ever deleted by a swipe: that would be too easy to do by accident.
struct SerendipityView: View {
    @Query(sort: \Item.created) private var items: [Item]
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var app
    @State private var deck: [UUID] = []
    @State private var drag: CGSize = .zero
    @State private var leaving: CGFloat = 0
    @State private var path: [Item] = []
    @State private var decisions = 0
    @Namespace private var glass
    @Namespace private var zoom

    private var current: Item? { deck.first.flatMap { id in items.first { $0.id == id } } }
    private var next: Item? { deck.dropFirst().first.flatMap { id in items.first { $0.id == id } } }

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                Text(current == nil ? " " : "\(deck.count) to revisit")
                    .font(Font.M.caption)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
                    .padding(.bottom, 12)

                ZStack {
                    if let next {
                        ItemCard(item: next, large: true)
                            .scaleEffect(0.94)
                            .offset(y: 18)
                            .opacity(0.6)
                            .allowsHitTesting(false)
                    }
                    if let current {
                        ItemCard(item: current, large: true)
                            .contextMenu { ItemMenu(item: current) }
                            .matchedTransitionSource(id: current.id, in: zoom)
                            .overlay(alignment: .topLeading) { stamp }
                            .offset(x: drag.width + leaving, y: drag.height * 0.25)
                            .rotationEffect(.degrees(Double(drag.width + leaving) / 18), anchor: .bottom)
                            .gesture(swipe)
                            .onTapGesture { path = [current] }
                            .id(current.id)
                            .transition(.asymmetric(insertion: .scale(scale: 0.94).combined(with: .opacity), removal: .identity))
                        Text("Saved \(current.created.formatted(.relative(presentation: .named)))")
                            .font(.footnote).foregroundStyle(.secondary)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                            .offset(y: 28)
                    } else {
                        ContentUnavailableView {
                            Label("All caught up", systemImage: "sparkles")
                        } description: {
                            Text(items.isEmpty ? "Save a few things and they’ll resurface here." : "You’ve revisited everything lately. Come back in a few days.")
                        } actions: {
                            if !items.isEmpty { Button("Shuffle again") { buildDeck(force: true) }.buttonStyle(.glass) }
                        }
                    }
                }
                .frame(maxWidth: 380, maxHeight: .infinity)
                .padding(.horizontal, 28)

                if current != nil { controls.padding(.vertical, 26) }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.canvas)
            .navigationTitle("Serendipity")
            .navigationDestination(for: Item.self) { item in
                DetailView(item: item).navigationTransition(.zoom(sourceID: item.id, in: zoom))
            }
            .sensoryFeedback(.impact(weight: .medium), trigger: decisions)
            .onAppear { if deck.isEmpty { buildDeck() } }
        }
    }

    @ViewBuilder private var stamp: some View {
        let x: CGFloat = drag.width
        if abs(x) > 24 {
            Label(x > 0 ? "Keep" : "Not now", systemImage: x > 0 ? "heart.fill" : "clock.arrow.circlepath")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(x > 0 ? Color.ember : Color.secondary)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .glassEffect(.regular, in: .capsule)
                .padding(14)
                .opacity(Double(min(CGFloat(1), (abs(x) - 24) / 60)))
                .frame(maxWidth: .infinity, alignment: x > 0 ? .leading : .trailing)
        }
    }

    private var swipe: some Gesture {
        DragGesture()
            .onChanged { drag = $0.translation }
            .onEnded { v in
                let predicted = v.predictedEndTranslation.width
                if abs(predicted) > 160 || abs(v.translation.width) > 120 { decide(keep: predicted > 0) }
                else { withAnimation(.spring(response: 0.4, dampingFraction: 0.7)) { drag = .zero } }
            }
    }

    private var controls: some View {
        GlassEffectContainer(spacing: 24) {
            HStack(spacing: 24) {
                Button { decide(keep: false) } label: {
                    Image(systemName: "clock.arrow.circlepath").font(.title3.weight(.semibold)).frame(width: 64, height: 64)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("let", in: glass)
                .accessibilityLabel("Not now")

                Button { if let c = current { path = [c] } } label: {
                    Image(systemName: "arrow.up.left.and.arrow.down.right").font(.body.weight(.semibold)).frame(width: 50, height: 50)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .glassEffectID("open", in: glass)
                .accessibilityLabel("Open")

                Button { decide(keep: true) } label: {
                    Image(systemName: "heart.fill").font(.title3.weight(.semibold)).foregroundStyle(.white).frame(width: 64, height: 64)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.tint(.ember).interactive(), in: .circle)
                .glassEffectID("keep", in: glass)
                .accessibilityLabel("Keep")
            }
        }
    }

    private func decide(keep: Bool) {
        guard let item = current else { return }
        decisions += 1
        withAnimation(.easeIn(duration: 0.28)) { leaving = keep ? 520 : -520 }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.26))
            // Keep: rest for a week. Not now: come back in a couple of days.
            item.seenAt = keep ? .now : .now.addingTimeInterval(-5 * 86400)
            try? context.save()
            drag = .zero
            leaving = 0
            withAnimation(.murmur) { _ = deck.removeFirst() }
        }
    }

    private func buildDeck(force: Bool = false) {
        let week = Date.now.addingTimeInterval(-7 * 86400)
        var pool = items.filter { !$0.done && (force || ($0.seenAt ?? .distantPast) < week) }
        pool.sort { ($0.seenAt ?? $0.created) < ($1.seenAt ?? $1.created) }
        deck = Array(pool.prefix(40)).shuffled().map(\.id)
    }
}
