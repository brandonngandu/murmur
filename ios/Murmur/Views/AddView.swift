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

    @State private var kind: AddKind = .note
    @State private var title = ""
    @State private var text = ""
    @State private var link = ""
    @State private var source = ""
    @State private var important = false
    @State private var photo: PhotosPickerItem?
    @State private var image: UIImage?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Picker("Kind", selection: $kind.animation(.snappy)) {
                        ForEach(AddKind.allCases) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)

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
                    .padding(.top, 4)
                }
                .padding(20)
            }
            .background(Color.canvas)
            .navigationTitle("Add to Mind")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { save() }
                        .disabled(!canSave)
                }
                ToolbarItem(placement: .topBarLeading) {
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
                    .labelStyle(.iconOnly)
                    .buttonBorderShape(.circle)
                }
            }
            .onAppear { focused = true }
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

    // MARK: fields

    private var noteFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            TextField("Title", text: $title)
                .font(.thought(.title, weight: .semibold))
            TextField("Start writing…", text: $text, axis: .vertical)
                .font(.thought(.title3))
                .lineLimit(8...)
                .focused($focused)
            Button {
                text += (text.isEmpty || text.hasSuffix("\n") ? "" : "\n") + "☐ "
                focused = true
            } label: {
                Label("Checklist item", systemImage: "checklist")
            }
            .buttonStyle(.glass)
        }
        .padding(18)
        .background(Color.paper, in: .rect(cornerRadius: 22, style: .continuous))
        .cardShadow()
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
                .font(.thought(.body))
            Text("Murmur fetches the title and preview for you.")
                .font(.footnote).foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color.card, in: .rect(cornerRadius: 22, style: .continuous))
        .cardShadow()
    }

    private var quoteFields: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image(systemName: "quote.opening").font(.largeTitle.weight(.bold)).foregroundStyle(Color.ember)
            TextField("The words worth keeping", text: $text, axis: .vertical)
                .font(.thought(.title2))
                .lineLimit(3...)
                .focused($focused)
            TextField("Who said it, or where it’s from", text: $source)
                .font(.headline)
                .foregroundStyle(.secondary)
        }
        .padding(18)
        .background(Color.card, in: .rect(cornerRadius: 22, style: .continuous))
        .cardShadow()
    }

    private var imageFields: some View {
        VStack(spacing: 14) {
            PhotosPicker(selection: $photo, matching: .images, photoLibrary: .shared()) {
                ZStack {
                    if let image {
                        Image(uiImage: image).resizable().scaledToFit()
                            .clipShape(.rect(cornerRadius: 22, style: .continuous))
                            .transition(.scale(scale: 0.9).combined(with: .opacity))
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "photo.on.rectangle.angled").font(.system(size: 40))
                            Text("Choose a photo or screenshot").font(.headline)
                        }
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 220)
                        .background(Color.card, in: .rect(cornerRadius: 22, style: .continuous))
                    }
                }
            }
            .buttonStyle(.plain)
            TextField("Caption (optional)", text: $title)
                .font(.thought(.body))
                .padding(14)
                .background(Color.card, in: .rect(cornerRadius: 16, style: .continuous))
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
