import SwiftUI

extension Color {
    static let ember = Color.accentColor
    static let emberDeep = Color(red: 1.0, green: 0.29, blue: 0.04)
    static let emberLight = Color(red: 1.0, green: 0.54, blue: 0.24)
    static let canvas = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let paper = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark
        ? UIColor(red: 0.13, green: 0.125, blue: 0.115, alpha: 1)
        : UIColor(red: 1.0, green: 0.993, blue: 0.97, alpha: 1) })

    init(hex: String) {
        let v = UInt32(hex.replacingOccurrences(of: "#", with: ""), radix: 16) ?? 0
        self.init(hex: v)
    }
    init(hex v: UInt32) {
        self.init(red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}

extension Font {
    /// New York, Apple's serif, for the person's own words.
    static func thought(_ style: Font.TextStyle, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif, weight: weight)
    }
}

extension Animation {
    static let murmur = Animation.spring(response: 0.42, dampingFraction: 0.82)
    static let snappy = Animation.spring(response: 0.3, dampingFraction: 0.78)
}

/// A soft, layered shadow like Apple's own cards.
struct CardShadow: ViewModifier {
    @Environment(\.colorScheme) private var scheme
    func body(content: Content) -> some View {
        content
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.04), radius: 1, y: 1)
            .shadow(color: .black.opacity(scheme == .dark ? 0 : 0.06), radius: 12, y: 6)
    }
}
extension View {
    func cardShadow() -> some View { modifier(CardShadow()) }
}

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
    let t = Int(s.rounded())
    return String(format: "%d:%02d", t / 60, t % 60)
}
