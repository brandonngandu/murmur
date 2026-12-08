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
    @State private var organizing = false
    @FocusState private var focus: Field?
    enum Field { case title, body, note, tag }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                media
                titleField
                if let s = item.summary, !s.isEmpty { summary(s) }
                content
                if let r = item.recognizedText, !r.isEmpty {
                    section("Text in image") { Text(r).font(.callout).textSelection(.enabled) }
                }
                tags
                if !item.colorHexes.isEmpty { colors }
                section("Mind notes") {
                    TextField("Add a note to yourself…", text: $item.note, axis: .vertical)
                        .font(.thought(.body))
                        .focused($focus, equals: .note)
                        .lineLimit(2...)
                }
                spacesSection
                meta
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 40)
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
                    withAnimation(.murmur) { item.starred.toggle() }
                } label: {
                    Image(systemName: item.starred ? "star.fill" : "star")
                        .foregroundStyle(item.starred ? Color.ember : .primary)
                        .contentTransition(.symbolEffect(.replace))
                }
                .accessibilityLabel(item.starred ? "Not important" : "Important")
                .sensoryFeedback(.impact(weight: .light), trigger: item.starred)

                Button {
                    withAnimation(.murmur) { item.done.toggle() }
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
                    app.say("Deleted")
                }
            }
        }
        .onChange(of: item.title) { _, _ in if focus == .title { item.userTitle = true } }
        .onDisappear {
            Tagger.retag(item)
            try? context.save()
        }
    }

    // MARK: sections

    @ViewBuilder private var media: some View {
        switch item.kind {
        case .image:
            StoredImage(name: item.imageFile, aspect: item.imageAspect)
                .clipShape(.rect(cornerRadius: 22, style: .continuous))
                .cardShadow()
                .padding(.top, 8)
        case .link:
            VStack(alignment: .leading, spacing: 12) {
                if item.imageFile != nil {
                    StoredImage(name: item.imageFile, aspect: max(item.imageAspect, 1.2))
                        .clipShape(.rect(cornerRadius: 22, style: .continuous))
                        .cardShadow()
                }
                if let url = item.url {
                    Link(destination: url) {
                        Label(item.siteName ?? item.host, systemImage: "safari")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                    }
                    .buttonStyle(.glass)
                }
            }
            .padding(.top, 8)
        case .voice:
            VoicePlayer(item: item).padding(.top, 8)
        default:
            EmptyView()
        }
    }

    @ViewBuilder private var titleField: some View {
        if item.kind != .quote {
            TextField(item.kind == .voice ? "Voice note" : "Untitled", text: $item.title, axis: .vertical)
                .font(.thought(.largeTitle, weight: .semibold))
                .focused($focus, equals: .title)
                .submitLabel(.done)
        }
    }

    private func summary(_ s: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label("Summary", systemImage: "apple.intelligence")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
            Text(s).font(.thought(.title3))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.emberLight.opacity(0.6), .purple.opacity(0.35), .blue.opacity(0.3)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
        }
    }

    @ViewBuilder private var content: some View {
        switch item.kind {
        case .note:
            if editingNote || item.text.isEmpty {
                TextField("Start writing…", text: $item.text, axis: .vertical)
                    .font(.thought(.title3))
                    .focused($focus, equals: .body)
                    .lineLimit(6...)
                    .onAppear { if item.text.isEmpty { focus = .body } }
            } else {
                NoteBody(text: item.text, lineLimit: 500) { toggleLine($0) }
                    .font(.thought(.title3))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(.rect)
                    .onTapGesture { withAnimation(.snappy) { editingNote = true }; focus = .body }
            }
        case .voice:
            section("Transcript") {
                TextField("Type or dictate what you said", text: $item.text, axis: .vertical)
                    .font(.thought(.body))
                    .focused($focus, equals: .body)
                    .lineLimit(3...)
            }
        case .quote:
            VStack(alignment: .leading, spacing: 12) {
                Image(systemName: "quote.opening").font(.largeTitle.weight(.bold)).foregroundStyle(Color.ember)
                TextField("Quote", text: $item.text, axis: .vertical)
                    .font(.thought(.title, weight: .regular))
                    .focused($focus, equals: .body)
                TextField("Source", text: Binding(get: { item.source ?? "" }, set: { item.source = $0 }))
                    .font(.headline)
                    .foregroundStyle(.secondary)
            }
            .padding(.top, 12)
        case .image, .link:
            TextField(item.kind == .image ? "Add a caption" : "Why did you save this?", text: $item.text, axis: .vertical)
                .font(.thought(.body))
                .focused($focus, equals: .body)
        }
    }

    private var tags: some View {
        section("Tags") {
            FlowLayout(spacing: 8) {
                ForEach(item.tags, id: \.self) { tag in
                    let smart = !item.manualTags.contains(tag)
                    HStack(spacing: 4) {
                        Text("#" + tag)
                        Button { removeTag(tag) } label: { Image(systemName: "xmark").font(.caption2.weight(.bold)) }
                            .buttonStyle(.plain)
                            .foregroundStyle(.secondary)
                            .accessibilityLabel("Remove tag \(tag)")
                    }
                    .font(.subheadline)
                    .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 7)
                    .foregroundStyle(smart ? Color.ember : .primary)
                    .background(smart ? Color.ember.opacity(0.13) : Color.secondary.opacity(0.12), in: .capsule)
                    .transition(.scale.combined(with: .opacity))
                }
                TextField("Add tag", text: $newTag)
                    .font(.subheadline)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .focused($focus, equals: .tag)
                    .submitLabel(.done)
                    .onSubmit(addTag)
                    .frame(minWidth: 90)
                    .padding(.vertical, 7)
            }
        }
    }

    private var colors: some View {
        section("Colours") {
            HStack(spacing: 12) {
                ForEach(Array(zip(item.colorNames, item.colorHexes)), id: \.0) { name, hex in
                    Circle().fill(Color(hex: hex))
                        .frame(width: 34, height: 34)
                        .overlay(Circle().strokeBorder(.white.opacity(0.7), lineWidth: 2))
                        .shadow(color: .black.opacity(0.12), radius: 3, y: 1)
                        .accessibilityLabel(name)
                }
            }
        }
    }

    private var spacesSection: some View {
        section("Spaces") {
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
                            Label(space.name, systemImage: on ? "checkmark" : space.symbol)
                                .font(.subheadline.weight(on ? .semibold : .regular))
                        }
                        .buttonStyle(.glass)
                        .tint(on ? .ember : nil)
                        .disabled(auto)
                    }
                }
            }
        }
    }

    private var meta: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Saved \(item.created.formatted(date: .long, time: .shortened))")
            if let u = item.urlString { Text(u).lineLimit(2) }
            if let d = item.imageDescription { Text(d) }
            if !item.enriched {
                Label("Organizing…", systemImage: "sparkles").foregroundStyle(Color.ember)
            }
        }
        .font(.footnote)
        .foregroundStyle(.secondary)
    }

    private func section<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.footnote.weight(.semibold)).foregroundStyle(.secondary).textCase(nil)
            content()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.card, in: .rect(cornerRadius: 20, style: .continuous))
    }

    // MARK: actions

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
        HStack(spacing: 16) {
            Button { playback.toggle() } label: {
                Image(systemName: playback.isPlaying ? "pause.fill" : "play.fill")
                    .font(.title2.weight(.semibold))
                    .foregroundStyle(.white)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 60, height: 60)
            }
            .glassEffect(.regular.tint(.ember).interactive(), in: .circle)
            .accessibilityLabel(playback.isPlaying ? "Pause" : "Play")
            .sensoryFeedback(.impact(weight: .light), trigger: playback.isPlaying)
            .disabled(item.audioFile == nil)

            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { geo in
                    WaveformView(peaks: item.peaks, progress: playback.progress, bars: 46)
                        .contentShape(.rect)
                        .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                            playback.seek(min(max(v.location.x / geo.size.width, 0), 1))
                        })
                }
                .frame(height: 44)
                HStack {
                    Text(formatDuration(playback.current))
                    Spacer()
                    Text(formatDuration(item.duration))
                }
                .font(.caption.monospacedDigit())
                .foregroundStyle(.secondary)
            }
        }
        .padding(16)
        .background(Color.card, in: .rect(cornerRadius: 24, style: .continuous))
        .cardShadow()
        .onAppear { if let f = item.audioFile { playback.load(Media.url(f)) } }
        .onDisappear { playback.pause() }
    }
}
