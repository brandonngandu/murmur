import SwiftUI
import SwiftData
import AVFoundation

struct DetailView: View {
    @Bindable var item: Item
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var app
    @Query(sort: \Space.created) private var spaces: [Space]
    @State private var editingNote = false
    @State private var newTag = ""
    @State private var confirmDelete = false
    @FocusState private var focus: Field?
    enum Field { case title, body, note, tag }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                media
                header.padding(.top, item.kind == .note || item.kind == .quote ? 4 : 22)
                if let s = item.summary, !s.isEmpty { summary(s).padding(.top, 22) }
                content.padding(.top, 22)
                if let r = item.recognizedText, !r.isEmpty {
                    section("Text in image") { Text(r).font(.callout).foregroundStyle(.secondary).textSelection(.enabled) }
                }
                section("Tags") { tags }
                if !item.colorHexes.isEmpty { section("Colours") { colors } }
                section("Spaces") { spacesRow }
                section("Mind notes") {
                    TextField("Add a note to yourself…", text: $item.note, axis: .vertical)
                        .font(Font.M.reading)
                        .focused($focus, equals: .note)
                        .lineLimit(1...)
                }
                footer.padding(.top, 28)
            }
            .padding(.horizontal, 22)
            .padding(.bottom, 48)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Color.canvas)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let text = Actions.shareText(item) {
                    ShareLink(item: text) { Image(systemName: "square.and.arrow.up") }
                }
            }
            ToolbarItemGroup(placement: .bottomBar) {
                Button {
                    withAnimation(.snappy) { item.starred.toggle() }
                } label: {
                    Image(systemName: item.starred ? "star.fill" : "star")
                        .foregroundStyle(item.starred ? Color.ember : .primary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(item.starred ? "Not important" : "Important")
                .sensoryFeedback(.impact(weight: .light), trigger: item.starred)

                Button {
                    withAnimation(.snappy) { item.done.toggle() }
                } label: {
                    Image(systemName: item.done ? "checkmark.circle.fill" : "checkmark.circle")
                        .foregroundStyle(item.done ? Color.ember : .primary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(item.done ? "Mark as open" : "Mark as done")
                .sensoryFeedback(.success, trigger: item.done) { _, new in new }

                Spacer()

                Button(role: .destructive) { confirmDelete = true } label: { Image(systemName: "trash") }
                    .accessibilityLabel("Delete")
            }
            ToolbarItemGroup(placement: .keyboard) {
                if focus == .body, item.kind == .note {
                    Button("Checklist item", systemImage: "checklist") { addChecklistLine() }
                }
                Spacer()
                Button("Done") { focus = nil }.fontWeight(.semibold)
            }
        }
        .confirmationDialog("Delete this card?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                dismiss()
                Task {
                    try? await Task.sleep(for: .seconds(0.35))
                    Actions.delete(item, in: context)
                    app.say("Deleted", symbol: "trash.fill")
                }
            }
        } message: {
            Text("It will be removed from your mind and every space.")
        }
        .onChange(of: item.title) { _, _ in if focus == .title { item.userTitle = true } }
        .onChange(of: focus) { _, f in if f != .body { editingNote = false } }
        .onDisappear {
            Tagger.retag(item)
            try? context.save()
        }
    }

    // MARK: Sections

    @ViewBuilder private var media: some View {
        switch item.kind {
        case .image:
            StoredImage(name: item.imageFile, aspect: item.imageAspect)
                .cardSurface(.fill)
                .padding(.top, 8)
        case .link:
            if item.imageFile != nil {
                StoredImage(name: item.imageFile, aspect: max(item.imageAspect, 1.2))
                    .cardSurface(.fill)
                    .padding(.top, 8)
            }
        case .voice:
            VoicePlayer(item: item).padding(.top, 8)
        default:
            EmptyView()
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: item.kind == .link ? (item.sub?.symbol ?? item.kind.symbol) : item.kind.symbol)
                Text(metaLine)
            }
            .font(.footnote.weight(.semibold))
            .foregroundStyle(.secondary)

            if item.kind != .quote {
                TextField(item.kind == .voice ? "Voice note" : "Untitled", text: $item.title, axis: .vertical)
                    .font(Font.M.title)
                    .focused($focus, equals: .title)
                    .submitLabel(.done)
            }
            if item.kind == .link, let url = item.url {
                Link(destination: url) {
                    HStack(spacing: 5) {
                        Text(item.siteName ?? item.host)
                        Image(systemName: "arrow.up.right").imageScale(.small)
                    }
                    .font(.subheadline.weight(.semibold))
                }
                .tint(Color.ember)
            }
        }
    }

    private var metaLine: String {
        var parts: [String] = []
        if item.kind == .link, let sub = item.sub, sub != .other { parts.append(sub.label) } else { parts.append(item.kind.label) }
        if item.kind == .voice { parts.append(formatDuration(item.duration)) }
        parts.append(item.created.friendly)
        return parts.joined(separator: "  ·  ")
    }

    private func summary(_ s: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Capsule().fill(Color.ember).frame(width: 3)
            VStack(alignment: .leading, spacing: 6) {
                SectionLabel("Summary", symbol: "sparkles")
                Text(s).font(Font.M.reading).lineSpacing(3)
            }
        }
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .note:
            if editingNote || item.text.isEmpty {
                TextField("Start writing…", text: $item.text, axis: .vertical)
                    .font(.system(.title3, design: .serif))
                    .lineSpacing(4)
                    .focused($focus, equals: .body)
                    .lineLimit(6...)
                    .onAppear { if item.text.isEmpty { focus = .body } }
            } else {
                NoteBody(text: item.text, lineLimit: 500, font: .system(.title3, design: .serif)) { toggleLine($0) }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture { withAnimation(.snappy) { editingNote = true }; focus = .body }
            }
        case .voice:
            VStack(alignment: .leading, spacing: 10) {
                SectionLabel("Transcript")
                TextField("Type or dictate what you said", text: $item.text, axis: .vertical)
                    .font(Font.M.reading)
                    .lineSpacing(4)
                    .focused($focus, equals: .body)
                    .lineLimit(3...)
            }
        case .quote:
            VStack(alignment: .leading, spacing: 14) {
                Text("“")
                    .font(.system(size: 64, design: .serif))
                    .foregroundStyle(Color.ember)
                    .frame(height: 34, alignment: .top)
                TextField("Quote", text: $item.text, axis: .vertical)
                    .font(.system(.title, design: .serif).italic())
                    .lineSpacing(4)
                    .focused($focus, equals: .body)
                TextField("Source", text: Binding(get: { item.source ?? "" }, set: { item.source = $0 }))
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
        case .image, .link:
            TextField(item.kind == .image ? "Add a caption" : "Why did you save this?", text: $item.text, axis: .vertical)
                .font(Font.M.reading)
                .focused($focus, equals: .body)
        }
    }

    private var tags: some View {
        FlowLayout(spacing: 8) {
            ForEach(item.tags, id: \.self) { tag in
                let smart = !item.manualTags.contains(tag)
                Button { removeTag(tag) } label: {
                    HStack(spacing: 5) {
                        if smart { Image(systemName: "sparkle").imageScale(.small).foregroundStyle(Color.ember) }
                        Text(tag)
                        Image(systemName: "xmark").font(.caption2.weight(.bold)).foregroundStyle(.tertiary)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .background(Color.fill, in: .capsule)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(tag). Double-tap to remove.")
                .transition(.scale.combined(with: .opacity))
            }
            HStack(spacing: 5) {
                Image(systemName: "plus").imageScale(.small).foregroundStyle(.secondary)
                TextField("Add tag", text: $newTag)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .tag)
                    .submitLabel(.done)
                    .onSubmit(addTag)
                    .fixedSize()
            }
            .font(.subheadline)
            .padding(.horizontal, 12).padding(.vertical, 7)
            .overlay { Capsule().strokeBorder(Color.primary.opacity(0.15), style: StrokeStyle(lineWidth: 1, dash: [3, 3])) }
        }
    }

    private var colors: some View {
        HStack(spacing: 10) {
            ForEach(Array(zip(item.colorNames, item.colorHexes)), id: \.0) { name, hex in
                VStack(spacing: 6) {
                    Circle().fill(Color(hex: hex))
                        .frame(width: 30, height: 30)
                        .overlay(Circle().strokeBorder(Color.hairline, lineWidth: 1))
                    Text(name.capitalized).font(.caption2).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private var spacesRow: some View {
        if spaces.isEmpty {
            Text("Create spaces in the Spaces tab.").font(.subheadline).foregroundStyle(.secondary)
        } else {
            FlowLayout(spacing: 8) {
                ForEach(spaces) { space in
                    let on = space.contains(item)
                    let auto = on && !item.spaceIDs.contains(space.id)
                    Button {
                        withAnimation(.snappy) {
                            if let i = item.spaceIDs.firstIndex(of: space.id) { item.spaceIDs.remove(at: i) }
                            else if !auto { item.spaceIDs.append(space.id) }
                        }
                    } label: {
                        Chip(title: space.name, symbol: on ? "checkmark" : space.symbol, selected: on)
                    }
                    .buttonStyle(.plain)
                    .disabled(auto)
                    .accessibilityHint(auto ? "Added automatically by the space’s search." : "")
                    .sensoryFeedback(.selection, trigger: on)
                }
            }
        }
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Saved \(item.created.formatted(date: .long, time: .shortened))")
            if let u = item.urlString { Text(u).lineLimit(2) }
            if let d = item.imageDescription { Text(d) }
            if !item.enriched {
                Label("Organizing…", systemImage: "sparkle").foregroundStyle(Color.ember)
            }
        }
        .font(.footnote)
        .foregroundStyle(.tertiary)
    }

    /// A titled group, separated from the one above by a hairline.
    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Rectangle().fill(Color.hairline).frame(height: 1).padding(.bottom, 8)
            SectionLabel(title)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 26)
    }

    // MARK: Actions

    private func addTag() {
        let t = Tagger.normalize(newTag)
        newTag = ""
        guard !t.isEmpty else { return }
        withAnimation(.snappy) {
            if !item.manualTags.contains(t) { item.manualTags.append(t) }
            item.removedTags.removeAll { $0 == t }
            Tagger.retag(item)
        }
        focus = .tag
    }

    private func removeTag(_ t: String) {
        withAnimation(.snappy) {
            item.manualTags.removeAll { $0 == t }
            if !item.removedTags.contains(t) { item.removedTags.append(t) }
            Tagger.retag(item)
        }
    }

    private func toggleLine(_ i: Int) {
        var lines = item.text.components(separatedBy: "\n")
        guard lines.indices.contains(i) else { return }
        if lines[i].hasPrefix("☐") { lines[i] = "☑" + lines[i].dropFirst() }
        else if lines[i].hasPrefix("☑") { lines[i] = "☐" + lines[i].dropFirst() }
        withAnimation(.snappy) { item.text = lines.joined(separator: "\n") }
    }

    private func addChecklistLine() {
        if item.text.isEmpty || item.text.hasSuffix("\n") { item.text += "☐ " } else { item.text += "\n☐ " }
    }
}

/// Wraps its children onto new lines, like tags in Mail or Reminders.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 320
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += size.width + spacing
            rowH = max(rowH, size.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowH = max(rowH, size.height)
        }
    }
}

// MARK: - Playback

@Observable
final class AudioPlayback: NSObject, AVAudioPlayerDelegate {
    var isPlaying = false
    var progress: Double = 0
    var current: Double = 0
    private var player: AVAudioPlayer?
    private var timer: Timer?

    func load(_ url: URL) {
        player = try? AVAudioPlayer(contentsOf: url)
        player?.delegate = self
        player?.prepareToPlay()
    }

    var duration: Double { player?.duration ?? 0 }

    func toggle() {
        guard let player else { return }
        if player.isPlaying { pause(); return }
        try? AVAudioSession.sharedInstance().setCategory(.playback, mode: .spokenAudio)
        try? AVAudioSession.sharedInstance().setActive(true)
        player.play()
        isPlaying = true
        timer = Timer.scheduledTimer(withTimeInterval: 1 / 30, repeats: true) { [weak self] _ in
            guard let self, let p = self.player else { return }
            self.current = p.currentTime
            self.progress = p.duration > 0 ? p.currentTime / p.duration : 0
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
        timer?.invalidate()
    }

    func seek(_ fraction: Double) {
        guard let player else { return }
        player.currentTime = fraction * player.duration
        current = player.currentTime
        progress = fraction
    }

    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        timer?.invalidate()
        isPlaying = false
        progress = 0
        current = 0
    }
}

struct VoicePlayer: View {
    let item: Item
    @State private var playback = AudioPlayback()

    var body: some View {
        VStack(spacing: 14) {
            GeometryReader { geo in
                WaveformView(peaks: item.peaks, progress: playback.progress, bars: 48)
                    .contentShape(.rect)
                    .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                        playback.seek(min(max(v.location.x / geo.size.width, 0), 1))
                    })
            }
            .frame(height: 56)
            .accessibilityElement()
            .accessibilityLabel("Playback position")
            .accessibilityValue(formatDuration(playback.current))
            .accessibilityAdjustableAction { dir in
                let step = 5 / max(item.duration, 1)
                playback.seek(min(max(playback.progress + (dir == .increment ? step : -step), 0), 1))
            }

            HStack {
                Text(formatDuration(playback.current))
                    .frame(width: 54, alignment: .leading)
                Spacer()
                Button { playback.toggle() } label: {
                    Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.white)
                        .contentTransition(.symbolEffect(.replace))
                        .frame(width: 58, height: 58)
                        .background(LinearGradient(colors: [.emberLight, .emberDeep], startPoint: .top, endPoint: .bottom), in: .circle)
                }
                .buttonStyle(CardPressStyle())
                .accessibilityLabel(playback.isPlaying ? "Pause" : "Play")
                .sensoryFeedback(.impact(weight: .light), trigger: playback.isPlaying)
                .disabled(item.audioFile == nil)
                Spacer()
                Text("-" + formatDuration(max(0, item.duration - playback.current)))
                    .frame(width: 54, alignment: .trailing)
            }
            .font(.caption.weight(.medium).monospacedDigit())
            .foregroundStyle(.secondary)
        }
        .padding(18)
        .cardSurface(.paper)
        .onAppear { if let f = item.audioFile { playback.load(Media.url(f)) } }
        .onDisappear { playback.pause() }
    }
}
