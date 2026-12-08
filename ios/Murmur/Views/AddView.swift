import SwiftUI
import SwiftData
import PhotosUI

struct AddView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(AppModel.self) private var app

    enum AddKind: String, CaseIterable, Identifiable {
        case note = "Note", link = "Link", quote = "Quote", image = "Image"
        var id: String { rawValue }
    }

    @State private var kind: AddKind
    @State private var title = ""
    @State private var text = ""
    @State private var link = ""
    @State private var source = ""
    @State private var important = false
    @State private var photo: PhotosPickerItem?
    @State private var image: UIImage?
    @FocusState private var focused: Bool

    init(initial: AddKind = .note) { _kind = State(initialValue: initial) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Kind", selection: $kind.animation(.snappy)) {
                        ForEach(AddKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

                    if kind != .image {
                        HStack { Spacer(); paste }
                    }

                    Group {
                        switch kind {
                        case .note: noteFields
                        case .link: linkFields
                        case .quote: quoteFields
                        case .image: imageFields
                        }
                    }
                    .transition(.blurReplace)

                    Toggle(isOn: $important) {
                        Label("Important", systemImage: "star")
                    }
                    .tint(.ember)
                    .padding(.horizontal, 18).padding(.vertical, 12)
                    .cardSurface(.card)
                }
                .padding(20)
            }
            .background(Color.canvas)
            .navigationTitle("Add to your mind")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .disabled(!canSave)
                }
            }
            .onAppear {
                if app.composeChecklist { text = "☐ "; app.composeChecklist = false }
                focused = kind != .image
            }
        }
        .presentationDetents([.large])
        .presentationDragIndicator(.visible)
        .onChange(of: photo) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    withAnimation(.murmur) { image = img }
                }
            }
        }
    }

    private var paste: some View {
                    PasteButton(payloadType: String.self) { strings in
                        guard let s = strings.first?.trimmingCharacters(in: .whitespacesAndNewlines), !s.isEmpty else { return }
                        Task { @MainActor in
                            if let u = URL(string: s), u.scheme?.hasPrefix("http") == true {
                                withAnimation(.snappy) { kind = .link }
                                link = s
                            } else if kind == .quote {
                                text = s
                            } else {
                                withAnimation(.snappy) { kind = .note }
                                text = s
                            }
                        }
                    }
                    .buttonBorderShape(.capsule)
                    .controlSize(.small)
                    .tint(.secondary)
    }

    // MARK: fields

    private var noteFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Title", text: $title)
                .font(Font.M.title)
            TextField("Start writing…", text: $text, axis: .vertical)
                .font(.system(.title3, design: .serif))
                .lineSpacing(4)
                .lineLimit(8...)
                .focused($focused)
            Button {
                text += (text.isEmpty || text.hasSuffix("\n") ? "" : "\n") + "☐ "
                focused = true
            } label: {
                Chip(title: "Checklist item", symbol: "checklist")
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .cardSurface(.paper)
    }

    private var linkFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Paste or type a link", text: $link)
                .keyboardType(.URL)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .font(.title3)
                .focused($focused)
            Divider()
            TextField("Why are you saving it? (optional)", text: $text, axis: .vertical)
                .font(Font.M.reading)
            Text("Murmur fetches the title and preview for you.")
                .font(.footnote).foregroundStyle(.tertiary)
        }
        .padding(18)
        .cardSurface(.card)
    }

    private var quoteFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("“")
                .font(.system(size: 56, design: .serif))
                .foregroundStyle(Color.ember)
                .frame(height: 30, alignment: .top)
            TextField("The words worth keeping", text: $text, axis: .vertical)
                .font(.system(.title2, design: .serif).italic())
                .lineLimit(3...)
                .focused($focused)
            TextField("Who said it, or where it’s from", text: $source)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .cardSurface(.card)
    }

    private var imageFields: some View {
        VStack(spacing: 14) {
            PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) {
                ZStack {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                            .clipShape(.cardShape)
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 34, weight: .light))
                            Text("Choose a photo or screenshot").font(.subheadline.weight(.semibold))
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 240)
                        .cardSurface(.card)
                    }
                }
            }
            .buttonStyle(.plain)
            TextField("Caption (optional)", text: $title)
                .font(Font.M.reading)
                .padding(16)
                .cardSurface(.card)
        }
    }

    // MARK: save

    private var canSave: Bool {
        switch kind {
        case .note: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || !title.isEmpty
        case .link: normalizedURL != nil
        case .quote: !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .image: image != nil
        }
    }

    private var normalizedURL: URL? {
        var s = link.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, s.contains(".") else { return nil }
        if !s.lowercased().hasPrefix("http") { s = "https://" + s }
        guard let u = URL(string: s), u.host() != nil else { return nil }
        return u
    }

    private func save() {
        let item: Item
        switch kind {
        case .note:
            item = Item(kind: .note)
            item.title = title.trimmingCharacters(in: .whitespaces)
            item.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .link:
            item = Item(kind: .link)
            item.urlString = normalizedURL?.absoluteString
            item.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        case .quote:
            item = Item(kind: .quote)
            item.text = text.trimmingCharacters(in: .whitespacesAndNewlines)
            item.source = source.trimmingCharacters(in: .whitespaces)
        case .image:
            item = Item(kind: .image)
            item.title = title.trimmingCharacters(in: .whitespaces)
            if let image {
                let scaled = image.downscaled(maxSide: 2000)
                item.imageFile = scaled.jpegData(compressionQuality: 0.85).flatMap { Media.save($0, ext: "jpg") }
                item.imageAspect = scaled.size.height > 0 ? scaled.size.width / scaled.size.height : 1
            }
        }
        item.userTitle = !item.title.isEmpty
        item.starred = important || Tagger.isImportant(item.title + " " + item.text)
        Tagger.retag(item)
        context.insert(item)
        try? context.save()
        dismiss()
        app.say("Saved to your mind")
        Task { await Organizer.process(item, in: context) }
    }
}

extension UIImage {
    func downscaled(maxSide: CGFloat) -> UIImage {
        let s = min(1, maxSide / max(size.width, size.height))
        guard s < 1 else { return self }
        let target = CGSize(width: size.width * s, height: size.height * s)
        return UIGraphicsImageRenderer(size: target).image { _ in draw(in: CGRect(origin: .zero, size: target)) }
    }
}
