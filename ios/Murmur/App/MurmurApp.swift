import SwiftUI
import SwiftData

@main
struct MurmurApp: App {
    let container: ModelContainer = {
        do { return try ModelContainer(for: Item.self, Space.self) }
        catch { fatalError("Could not open Murmur's library: \(error)") }
    }()

    init() { Appearance.apply() }

    var body: some Scene {
        WindowGroup {
            RootView()
                .tint(.ember)
                .task { if LaunchArgs.has("-demo") { DemoData.seedIfEmpty(container.mainContext) } }
        }
        .modelContainer(container)
    }
}

/// Launch arguments used for previews and automated screenshots.
enum LaunchArgs {
    static func has(_ flag: String) -> Bool { ProcessInfo.processInfo.arguments.contains(flag) }
    static func value(_ key: String) -> String? {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: key), i + 1 < a.count else { return nil }
        return a[i + 1]
    }
}

enum AppTab: Hashable { case mind, spaces, serendipity, search }

/// Shared app-wide UI state.
@Observable
final class AppModel {
    var tab: AppTab = .mind
    var showRecorder = false
    var showAdd = false
    var showSettings = false
    var focusSearch = false
    var revealed = false
    var toast: String?
    var toastSymbol = "checkmark.circle.fill"

    func say(_ s: String, symbol: String = "checkmark.circle.fill") {
        toastSymbol = symbol
        withAnimation(.murmur) { toast = s }
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(2.2))
            if toast == s { withAnimation(.murmur) { toast = nil } }
        }
    }
}

struct RootView: View {
    @State private var app = AppModel()
    @State private var introDone = LaunchArgs.has("-skipIntro")

    var body: some View {
        @Bindable var app = app
        ZStack {
            TabView(selection: $app.tab) {
                Tab("Mind", systemImage: "square.grid.2x2.fill", value: AppTab.mind) { MindView() }
                Tab("Spaces", systemImage: "square.stack.3d.up.fill", value: AppTab.spaces) { SpacesView() }
                Tab("Serendipity", systemImage: "sparkles", value: AppTab.serendipity) { SerendipityView() }
                Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) { SearchView() }
            }
            .tabBarMinimizeBehavior(.onScrollDown)
            .tabViewBottomAccessory { RecordAccessory() }

            if !introDone {
                IntroView {
                    introDone = true
                    withAnimation(.murmur) { app.revealed = true }
                }
                .zIndex(10)
                .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if let t = app.toast {
                Label(t, systemImage: app.toastSymbol)
                    .font(.subheadline.weight(.semibold))
                    .labelStyle(ToastLabelStyle())
                    .padding(.horizontal, 16).padding(.vertical, 11)
                    .glassEffect(.regular, in: .capsule)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .fullScreenCover(isPresented: $app.showRecorder) { RecorderView() }
        .sheet(isPresented: $app.showAdd) { AddView() }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .environment(app)
        .onAppear {
            if introDone { app.revealed = true }
            switch LaunchArgs.value("-tab") {
            case "spaces": app.tab = .spaces
            case "serendipity": app.tab = .serendipity
            case "search": app.tab = .search
            default: break
            }
            if LaunchArgs.has("-record") { app.showRecorder = true }
            if LaunchArgs.has("-add") { app.showAdd = true }
        }
    }
}

/// The glass bar above the tab bar. Voice is one tap away from anywhere; everything else is the plus.
struct RecordAccessory: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        HStack(spacing: 12) {
            Button {
                app.showRecorder = true
            } label: {
                HStack(spacing: 11) {
                    Image(systemName: "mic.fill")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 30, height: 30)
                        .background(LinearGradient(colors: [.emberLight, .emberDeep], startPoint: .top, endPoint: .bottom), in: .circle)
                    if placement != .inline {
                        Text("New voice note")
                            .font(.subheadline.weight(.semibold))
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("New voice note")

            if placement != .inline {
                Button { app.showAdd = true } label: {
                    Image(systemName: "plus")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(width: 34, height: 34)
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Add a note, link, quote or photo")
            }
        }
        .padding(.horizontal, 6)
        .sensoryFeedback(.impact(weight: .medium), trigger: app.showRecorder) { _, new in new }
    }
}

private struct ToastLabelStyle: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 7) {
            configuration.icon.foregroundStyle(Color.ember)
            configuration.title
        }
    }
}
