import SwiftUI
import SwiftData

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var items: [Item]
    @Query private var spaces: [Space]
    @AppStorage("liveTranscription") private var liveTranscription = true
    @State private var organizing = false
    @State private var done = 0

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        Image(systemName: "apple.intelligence")
                            .font(.title2)
                            .foregroundStyle(LinearGradient(colors: [.emberLight, .purple, .blue], startPoint: .topLeading, endPoint: .bottomTrailing))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple Intelligence").font(.headline)
                            Text(Organizer.appleIntelligenceAvailable
                                 ? "On. Titles, summaries and smart tags are written on your iPhone."
                                 : "Not available on this iPhone, or turned off in Settings. Murmur still tags, reads photos and finds colours on device.")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                    Button {
                        Task { await organizeAll() }
                    } label: {
                        HStack {
                            Label("Organize everything again", systemImage: "sparkles")
                            Spacer()
                            if organizing { Text("\(done)/\(items.count)").monospacedDigit().foregroundStyle(.secondary) }
                        }
                    }
                    .disabled(organizing || items.isEmpty)
                } header: { Text("Intelligence") } footer: {
                    Text("Nothing you save leaves your iPhone. Link previews are fetched directly from the page.")
                }

                Section("Voice notes") {
                    Toggle("Live transcription", isOn: $liveTranscription).tint(.ember)
                }

                Section("Your mind") {
                    LabeledContent("Cards", value: "\(items.count)")
                    LabeledContent("Voice notes", value: "\(items.filter { $0.kind == .voice }.count)")
                    LabeledContent("Spaces", value: "\(spaces.count)")
                    LabeledContent("Storage", value: storage)
                }

                Section {
                    LabeledContent("Version", value: Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")
                } footer: {
                    Text("Murmur keeps everything on this iPhone.")
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button(role: .close) { dismiss() } }
            }
        }
    }

    private var storage: String {
        let urls = (try? FileManager.default.contentsOfDirectory(at: Media.folder, includingPropertiesForKeys: [.fileSizeKey])) ?? []
        let bytes = urls.reduce(0) { $0 + ((try? $1.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0) }
        return ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)
    }

    private func organizeAll() async {
        organizing = true
        done = 0
        for item in items {
            await Organizer.process(item, in: context)
            done += 1
        }
        organizing = false
    }
}
