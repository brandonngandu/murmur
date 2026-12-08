import SwiftUI
import SwiftData

@main
struct MurmurApp: App {
    let container: ModelContainer = {
        do { return try ModelContainer(for: Item.self, Space.self) }
        catch { fatalError("Could not open Murmur's library: \(error)") }
    }()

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
    var revealed = false
    var toast: String?

    func say(_ s: String) {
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
                Text(t)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 18).padding(.vertical, 11)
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

/// The glass bar above the tab bar: one tap to start talking.
struct RecordAccessory: View {
    @Environment(AppModel.self) private var app
    @Environment(\.tabViewBottomAccessoryPlacement) private var placement

    var body: some View {
        Button {
            app.showRecorder = true
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "mic.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 30, height: 30)
                    .background(LinearGradient(colors: [.emberLight, .emberDeep], startPoint: .top, endPoint: .bottom), in: .circle)
                if placement != .inline {
                    Text("Record a thought")
                        .font(.subheadline.weight(.semibold))
                    Spacer(minLength: 0)
                    Image(systemName: "waveform")
                        .foregroundStyle(Color.ember)
                        .symbolEffect(.variableColor.iterative.reversing, options: .repeat(.periodic(delay: 2.5)))
                }
            }
            .padding(.horizontal, 6)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Record a voice note")
        .sensoryFeedback(.impact(weight: .medium), trigger: app.showRecorder) { _, new in new }
    }
}
