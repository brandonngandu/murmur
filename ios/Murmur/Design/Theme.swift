import SwiftUI
import UIKit

// MARK: - Murmur design system
//
// One canvas, one ink, one accent.
// • Canvas: warm paper in light, true black in dark. Cards sit on it with a hairline, never a heavy shadow.
// • Ink: New York (Apple's serif) for everything the person said or saved; SF Pro for the interface around it.
// • Ember is the only colour the interface owns. It means "your voice" and "important", nothing else.
// • Motion: one spring for everything that moves, so the whole app breathes at the same rate.

extension Color {
    /// Set explicitly: Color.accentColor resolves to the current tint, which would make `.tint(.ember)` circular.
    static let ember = dynamic(light: 0xFF5B14, dark: 0xFF6B2E)
    static let emberDeep = Color(red: 0.96, green: 0.27, blue: 0.04)
    static let emberLight = Color(red: 1.0, green: 0.52, blue: 0.24)

    /// The page everything sits on.
    static let canvas = dynamic(light: 0xF4F2EE, dark: 0x000000)
    /// A card.
    static let card = dynamic(light: 0xFFFFFF, dark: 0x1A1A1C)
    /// A card that holds the person's own writing: a touch warmer than `card`.
    static let paper = dynamic(light: 0xFFFDF8, dark: 0x1C1B19)
    /// Raised controls and quiet fills on top of a card.
    static let fill = dynamic(light: 0xECE9E3, dark: 0x2A2A2D)
    /// Lines between things.
    static let hairline = Color.primary.opacity(0.08)
    /// Primary text.
    static let ink = dynamic(light: 0x1C1B19, dark: 0xF5F3EF)

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light) })
    }

    init(hex: String) {
        let v = UInt32(hex.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0
        self.init(hex: v)
    }
    init(hex v: UInt32) {
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension UIColor {
    convenience init(hex v: UInt32) {
        self.init(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
    }
}

// MARK: Type

extension Font {
    /// New York, for the person's own words. Scales with Dynamic Type.
    static func thought(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }

    /// The type scale. Every screen uses only these.
    enum M {
        /// Screen titles and the big search line.
        static let display = Font.system(.largeTitle, design: .serif, weight: .medium)
        /// Detail page title.
        static let title = Font.system(.title, design: .serif, weight: .semibold)
        /// Card title.
        static let cardTitle = Font.system(.callout, design: .serif, weight: .semibold)
        /// Card body: transcripts, notes.
        static let cardBody = Font.system(.subheadline, design: .serif)
        /// Long reading text.
        static let reading = Font.system(.body, design: .serif)
        /// Quotes.
        static let quote = Font.system(.title3, design: .serif).italic()
        /// Captions under cards and metadata.
        static let caption = Font.caption.weight(.medium)
        /// Section labels.
        static let label = Font.footnote.weight(.semibold)
    }
}

// MARK: Shape & spacing

enum Metric {
    static let cardRadius: CGFloat = 20
    static let gutter: CGFloat = 12
    static let margin: CGFloat = 16
    static let cardPadding: CGFloat = 14
}

extension Shape where Self == RoundedRectangle {
    static var cardShape: RoundedRectangle { RoundedRectangle(cornerRadius: Metric.cardRadius, style: .continuous) }
}

// MARK: Motion

extension Animation {
    /// The one spring.
    static let murmur = Animation.spring(response: 0.45, dampingFraction: 0.86)
    /// For small, quick state changes.
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.82)
}

// MARK: Surfaces

/// A card surface: fill, hairline, and in light mode a shadow you feel more than see.
struct CardSurface: ViewModifier {
    var fill: Color = .card
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background(fill, in: .cardShape)
            .clipShape(.cardShape)
            .overlay { RoundedRectangle.cardShape.strokeBorder(Color.hairline, lineWidth: 0.5) }
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.05), radius: 14, y: 6)
    }
}

extension View {
    func cardSurface(_ fill: Color = .card) -> some View { modifier(CardSurface(fill: fill)) }
    /// Back-compat for views that only want the shadow.
    func cardShadow() -> some View {
        modifier(ShadowOnly())
    }
}

private struct ShadowOnly: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content.shadow(color: .black.opacity(scheme == .dark ? 0 : 0.05), radius: 14, y: 6)
    }
}

/// A small, quiet label above a group: "Summary", "Tags".
struct SectionLabel: View {
    let text: String
    var symbol: String?
    init(_ text: String, symbol: String? = nil) { self.text = text; self.symbol = symbol }

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol) }
            Text(text)
        }
        .font(Font.M.label)
        .foregroundStyle(.secondary)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A neutral capsule, used for tags, filters and spaces everywhere.
struct Chip: View {
    let title: String
    var symbol: String?
    var selected = false
    var accent = false

    var body: some View {
        HStack(spacing: 5) {
            if let symbol { Image(systemName: symbol).imageScale(.small) }
            Text(title)
        }
        .font(.subheadline.weight(selected ? .semibold : .regular))
        .foregroundStyle(selected ? Color(uiColor: .systemBackground) : accent ? Color.ember : Color.primary)
        .padding(.horizontal, 13)
        .padding(.vertical, 7)
        .background(selected ? Color.ink : accent ? Color.ember.opacity(0.12) : Color.fill, in: .capsule)
        .contentShape(.capsule)
    }
}

/// Configures the bits of UIKit chrome SwiftUI doesn't reach: serif large titles.
enum Appearance {
    static func apply() {
        let large = UIFont.preferredFont(forTextStyle: .largeTitle)
        let inline = UIFont.preferredFont(forTextStyle: .headline)
        func serif(_ f: UIFont, _ w: UIFont.Weight) -> UIFont {
            let base = UIFont.systemFont(ofSize: f.pointSize, weight: w)
            return UIFont(descriptor: base.fontDescriptor.withDesign(.serif) ?? base.fontDescriptor, size: f.pointSize)
        }
        let nav = UINavigationBar.appearance()
        nav.largeTitleTextAttributes = [.font: serif(large, .medium)]
        nav.titleTextAttributes = [.font: serif(inline, .semibold)]
    }
}

// MARK: Formatting

extension Date {
    var friendly: String {
        let cal = Calendar.current
        if cal.isDateInToday(self) { return formatted(date: .omitted, time: .shortened) }
        if cal.isDateInYesterday(self) { return "Yesterday" }
        if let days = cal.dateComponents([.day], from: self, to: .now).day, days < 7 {
            return formatted(.dateTime.weekday(.wide))
        }
        if cal.isDate(self, equalTo: .now, toGranularity: .year) { return formatted(.dateTime.month(.abbreviated).day()) }
        return formatted(.dateTime.month(.abbreviated).day().year())
    }
}

func formatDuration(_ s: Double) -> String {
    let t = Int(s.rounded(.down))
    return String(format: "%d:%02d", t / 60, t % 60)
}
