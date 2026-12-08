import Foundation
import SwiftData
import SwiftUI
import UIKit

enum Kind: String, Codable, CaseIterable, Identifiable {
    case voice, note, link, quote, image
    var id: String { rawValue }

    var label: String {
        switch self {
        case .voice: "Voice"
        case .note: "Note"
        case .link: "Link"
        case .quote: "Quote"
        case .image: "Image"
        }
    }

    var symbol: String {
        switch self {
        case .voice: "waveform"
        case .note: "text.alignleft"
        case .link: "link"
        case .quote: "quote.opening"
        case .image: "photo"
        }
    }
}

/// Finer-grained type, filled in by link inspection or on-device intelligence.
enum SubKind: String, Codable, CaseIterable {
    case article, video, product, music, place, recipe, book, idea, task, person, other

    var label: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .article: "doc.richtext"
        case .video: "play.rectangle"
        case .product: "bag"
        case .music: "music.note"
        case .place: "mappin.and.ellipse"
        case .recipe: "fork.knife"
        case .book: "book.closed"
        case .idea: "lightbulb"
        case .task: "checklist"
        case .person: "person"
        case .other: "square.grid.2x2"
        }
    }
}

@Model
final class Item {
    var id: UUID = UUID()
    var kindRaw: String = Kind.note.rawValue
    var subRaw: String?
    var title: String = ""
    var userTitle: Bool = false
    /// Body text: transcript for voice, body for notes (checklist lines start with ☐ / ☑), quote text, caption.
    var text: String = ""
    var urlString: String?
    var siteName: String?
    var source: String?
    var summary: String?
    var note: String = ""
    var tags: [String] = []
    var manualTags: [String] = []
    var removedTags: [String] = []
    var smartTags: [String] = []
    var colorNames: [String] = []
    var colorHexes: [String] = []
    var recognizedText: String?
    var imageDescription: String?
    var price: String?
    /// File name (in the media folder) of the audio recording.
    var audioFile: String?
    /// File name of the photo / link preview image.
    var imageFile: String?
    var imageAspect: Double = 0
    var duration: Double = 0
    var peaks: [Float] = []
    var starred: Bool = false
    var done: Bool = false
    var created: Date = Date()
    var seenAt: Date?
    var spaceIDs: [UUID] = []
    var enriched: Bool = false

    init(kind: Kind) {
        self.kindRaw = kind.rawValue
    }

    var kind: Kind {
        get { Kind(rawValue: kindRaw) ?? .note }
        set { kindRaw = newValue.rawValue }
    }
    var sub: SubKind? {
        get { subRaw.flatMap(SubKind.init(rawValue:)) }
        set { subRaw = newValue?.rawValue }
    }
    var url: URL? { urlString.flatMap(URL.init(string:)) }
    var host: String { url?.host()?.replacingOccurrences(of: "www.", with: "") ?? "" }

    var displayTitle: String {
        if !title.isEmpty { return title }
        switch kind {
        case .voice: return "Voice note"
        case .link: return host
        default: return text.split(separator: "\n").first.map(String.init) ?? ""
        }
    }

    /// Everything search looks through.
    var haystack: String {
        var parts: [String] = [kindRaw, title, text, note]
        let optionals: [String?] = [subRaw, summary, source, urlString, siteName, recognizedText, imageDescription, price]
        for o in optionals { if let o { parts.append(o) } }
        parts.append(contentsOf: tags)
        parts.append(contentsOf: colorNames)
        return parts.joined(separator: " ").lowercased()
    }
}

@Model
final class Space {
    var id: UUID = UUID()
    var name: String = ""
    var query: String = ""
    var symbol: String = "square.stack"
    var created: Date = Date()

    init(name: String, query: String, symbol: String = "square.stack") {
        self.name = name
        self.query = query
        self.symbol = symbol
    }

    func contains(_ item: Item) -> Bool {
        item.spaceIDs.contains(id) || (!query.isEmpty && SearchQuery.parse(query).matches(item, spaces: []))
    }
}

/// On-disk storage for audio and images (kept out of the database).
enum Media {
    static let folder: URL = {
        let url = URL.applicationSupportDirectory.appending(path: "media", directoryHint: .isDirectory)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }()

    static func url(_ name: String) -> URL { folder.appending(path: name) }

    static func newName(_ ext: String) -> String { UUID().uuidString + "." + ext }

    static func save(_ data: Data, ext: String) -> String? {
        let name = newName(ext)
        do { try data.write(to: url(name), options: .atomic); return name } catch { return nil }
    }

    static func delete(_ name: String?) {
        guard let name else { return }
        try? FileManager.default.removeItem(at: url(name))
    }

    private static let cache = NSCache<NSString, UIImage>()
    static func image(_ name: String?) -> UIImage? {
        guard let name else { return nil }
        if let img = cache.object(forKey: name as NSString) { return img }
        guard let img = UIImage(contentsOfFile: url(name).path(percentEncoded: false)) else { return nil }
        let prepared = img.preparingForDisplay() ?? img
        cache.setObject(prepared, forKey: name as NSString)
        return prepared
    }
}
