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

enum AppTab: Hashable { case mind, spaces, serendipity }

/// Shared app-wide UI state.
@Observable
final class AppModel {
    var tab: AppTab = .mind
    var showRecorder = false
    /// The orange "what's on your mind" screen.
    var showCapture = false
    /// The editor for a note, link, quote or image.
    var compose: AddView.AddKind?
    /// Start the note editor with a checklist line.
    var composeChecklist = false
    var showSettings = false
    var searching = false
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
    @AppStorage("onboarded") private var onboarded = false
    @State private var forceOnboarding = LaunchArgs.has("-onboarding")

    var body: some View {
        @Bindable var app = app
        ZStack {
            // Three roots stay alive so each keeps its scroll position and navigation.
            ZStack {
                tabRoot(.mind) { MindView() }
                tabRoot(.spaces) { SpacesView() }
                tabRoot(.serendipity) { SerendipityView() }
            }

            if introDone && (!onboarded || forceOnboarding) && !(LaunchArgs.has("-demo") && !forceOnboarding) {
                OnboardingView {
                    withAnimation(.murmur) { onboarded = true; forceOnboarding = false }
                }
                .transition(.opacity)
                .zIndex(5)
            }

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
                    .background(Color.card, in: .capsule)
                    .shadow(color: .black.opacity(0.1), radius: 16, y: 6)
                    .padding(.top, 6)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .fullScreenCover(isPresented: $app.showRecorder) { RecorderView() }
        .fullScreenCover(isPresented: $app.showCapture) { CaptureMenu() }
        .sheet(item: $app.compose) { AddView(initial: $0) }
        .sheet(isPresented: $app.showSettings) { SettingsView() }
        .environment(app)
        .onAppear {
            if introDone { app.revealed = true }
            switch LaunchArgs.value("-tab") {
            case "spaces": app.tab = .spaces
            case "serendipity": app.tab = .serendipity
            default: break
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(0.6))
                if LaunchArgs.has("-record") { app.showRecorder = true }
                if LaunchArgs.has("-add") { app.showCapture = true }
                if let k = LaunchArgs.value("-compose") { app.compose = AddView.AddKind(rawValue: k.capitalized) }
            }
        }
    }

    private func tabRoot<V: View>(_ tab: AppTab, @ViewBuilder content: () -> V) -> some View {
        let on = app.tab == tab
        return content()
            .opacity(on ? 1 : 0)
            .allowsHitTesting(on)
            .accessibilityHidden(!on)
            .zIndex(on ? 1 : 0)
    }
}

// MARK: - Tab bar

/// mymind's flat bar: three labelled icons on white, the current one in orange.
struct MurmurTabBar: View {
    @Environment(AppModel.self) private var app

    var body: some View {
        HStack(spacing: 0) {
            item(.mind, "Everything", "square.grid.2x2.fill")
            item(.spaces, "Spaces", "circle")
            item(.serendipity, "Serendipity", "hurricane")
        }
        .padding(.top, 9)
        .padding(.bottom, 2)
        .background {
            Color.chrome
                .ignoresSafeArea(edges: .bottom)
                .shadow(color: .black.opacity(0.05), radius: 14, y: -4)
        }
    }

    private func item(_ tab: AppTab, _ title: String, _ symbol: String) -> some View {
        let on = app.tab == tab
        return Button {
            if app.tab != tab { app.tab = tab }
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol)
                    .font(.system(size: 23, weight: .regular))
                    .symbolEffect(.bounce, value: on)
                    .frame(height: 28)
                Text(title).font(.system(size: 12, weight: .medium))
            }
            .foregroundStyle(on ? Color.ember : Color.ink.opacity(0.3))
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
        .sensoryFeedback(.selection, trigger: on) { _, new in new }
    }
}

/// A screen's top bar: optional leading control, centred title or wordmark, optional trailing control.
struct TopBar<Leading: View, Center: View, Trailing: View>: View {
    let leading: Leading
    let center: Center
    let trailing: Trailing

    init(@ViewBuilder leading: () -> Leading, @ViewBuilder center: () -> Center, @ViewBuilder trailing: () -> Trailing) {
        self.leading = leading()
        self.center = center()
        self.trailing = trailing()
    }

    var body: some View {
        ZStack {
            center
            HStack {
                leading
                Spacer()
                trailing
            }
        }
        .frame(height: 48)
        .padding(.horizontal, 14)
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
