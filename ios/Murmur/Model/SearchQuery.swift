import Foundation

/// Murmur's search language: free words plus operators such as
/// `#tag`, `type:video`, `color:red`, `site:youtube`, `is:important`, `is:todo`, `today`, `week`, `month`.
struct SearchQuery {
    enum Term {
        case word(String)
        case tag(String)
        case type(String)
        case color(String)
        case site(String)
        case important, todo, done, open
        case today, yesterday, week, month
    }

    var terms: [Term]

    static func parse(_ text: String) -> SearchQuery {
        let tokens = text.lowercased().split(whereSeparator: \.isWhitespace).map(String.init)
        return SearchQuery(terms: tokens.compactMap { tok in
            if tok.hasPrefix("#"), tok.count > 1 { return .tag(String(tok.dropFirst())) }
            if let r = tok.firstIndex(of: ":") {
                let key = tok[..<r], value = String(tok[tok.index(after: r)...])
                guard !value.isEmpty else { return nil }
                switch key {
                case "type", "is":
                    switch value {
                    case "important", "starred": return .important
                    case "todo": return .todo
                    case "done": return .done
                    case "open": return .open
                    default: return .type(value)
                    }
                case "color", "colour": return .color(value)
                case "site": return .site(value)
                default: return .word(tok)
                }
            }
            switch tok {
            case "today": return .today
            case "yesterday": return .yesterday
            case "week": return .week
            case "month": return .month
            default: return .word(tok)
            }
        })
    }

    var isEmpty: Bool { terms.isEmpty }

    func matches(_ item: Item, spaces: [Space]) -> Bool {
        if terms.isEmpty { return true }
        let cal = Calendar.current
        let startOfDay = cal.startOfDay(for: .now)
        lazy var hay = item.haystack
        for term in terms {
            let ok: Bool
            switch term {
            case .word(let w):
                if ColorNamer.palette[w] != nil, item.colorNames.contains(w) { ok = true } else { ok = hay.contains(w) }
            case .tag(let t): ok = item.tags.contains { $0.hasPrefix(t) }
            case .type(let t):
                let single = t.hasSuffix("s") ? String(t.dropLast()) : t
                ok = item.kindRaw == t || item.kindRaw == single || item.subRaw == t || item.subRaw == single
            case .color(let c): ok = item.colorNames.contains(c)
            case .site(let s): ok = item.host.contains(s)
            case .important: ok = item.starred
            case .todo: ok = item.tags.contains("todo") && !item.done
            case .done: ok = item.done
            case .open: ok = !item.done
            case .today: ok = item.created >= startOfDay
            case .yesterday: ok = item.created >= startOfDay.addingTimeInterval(-86400) && item.created < startOfDay
            case .week: ok = item.created >= startOfDay.addingTimeInterval(-6 * 86400)
            case .month: ok = item.created >= startOfDay.addingTimeInterval(-30 * 86400)
            }
            if !ok { return false }
        }
        return true
    }
}
