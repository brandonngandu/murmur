import SwiftUI
import SwiftData

/// Sample content, only used when the app is launched with `-demo` (automated screenshots).
enum DemoData {
    @MainActor
    static func seedIfEmpty(_ context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<Item>())) ?? 0
        guard count == 0 else { return }
        let now = Date.now
        func ago(_ h: Double) -> Date { now.addingTimeInterval(-h * 3600) }

        let v = Item(kind: .voice)
        v.title = "Call the dentist before Friday"
        v.userTitle = true
        v.text = "Don’t forget to call the dentist before Friday to move the cleaning, and ask about the bill from last time."
        v.summary = "Reschedule the dental cleaning and ask about last visit’s bill."
        v.duration = 14
        v.peaks = (0..<60).map { (i: Int) -> Float in
            let t = Double(i)
            let wave: Double = abs(sin(t * 0.45))
            let env: Double = 0.6 + 0.4 * cos(t * 0.13)
            return Float(0.25 + 0.6 * wave * env)
        }
        v.starred = true
        v.created = ago(0.5)

        let n = Item(kind: .note)
        n.title = "Weekend plan"
        n.text = "Slow morning, then the farmers market.\n☑ Buy flowers for Mum\n☐ Pick up film photos\n☐ Book table for Saturday"
        n.created = ago(3)

        let q = Item(kind: .quote)
        q.text = "Simplicity is not the absence of clutter. It’s about bringing order to complexity."
        q.source = "Design notebook"
        q.created = ago(7)

        let img = Item(kind: .image)
        img.title = "Morning light"
        if let r = gradientImage([UIColor(red: 1, green: 0.62, blue: 0.35, alpha: 1), UIColor(red: 0.98, green: 0.36, blue: 0.42, alpha: 1), UIColor(red: 0.45, green: 0.3, blue: 0.75, alpha: 1)], size: CGSize(width: 900, height: 1200)) {
            img.imageFile = r.0; img.imageAspect = r.1
        }
        img.colorNames = ["orange", "pink", "purple"]; img.colorHexes = ["FF9E59", "FA5C6B", "734DBF"]
        img.created = ago(20)

        let link = Item(kind: .link)
        link.urlString = "https://www.youtube.com/watch?v=dQw4w9WgXcQ"
        link.title = "The quiet power of making things by hand"
        link.siteName = "youtube.com"
        link.sub = .video
        if let r = gradientImage([UIColor(red: 0.12, green: 0.32, blue: 0.3, alpha: 1), UIColor(red: 0.42, green: 0.66, blue: 0.52, alpha: 1)], size: CGSize(width: 1280, height: 720)) {
            link.imageFile = r.0; link.imageAspect = r.1
        }
        link.created = ago(30)

        let v2 = Item(kind: .voice)
        v2.text = "Idea for the app: a weekly digest that plays back the three most important things I said."
        v2.title = "Idea for the app: a weekly digest…"
        v2.duration = 9
        v2.peaks = (0..<60).map { (i: Int) -> Float in
            let wave: Double = abs(sin(Double(i) * 0.8 + 1))
            return Float(0.2 + 0.7 * wave)
        }
        v2.created = ago(50)

        let article = Item(kind: .link)
        article.urlString = "https://example.com/slow-productivity"
        article.title = "Slow productivity: doing fewer things, better"
        article.siteName = "example.com"
        article.sub = .article
        article.summary = "An argument for fewer commitments, natural pace and obsessing over quality."
        article.created = ago(80)

        let img2 = Item(kind: .image)
        if let r = gradientImage([UIColor(red: 0.16, green: 0.45, blue: 0.85, alpha: 1), UIColor(red: 0.55, green: 0.85, blue: 0.95, alpha: 1)], size: CGSize(width: 1000, height: 1000)) {
            img2.imageFile = r.0; img2.imageAspect = r.1
        }
        img2.colorNames = ["blue", "teal"]; img2.colorHexes = ["2973D9", "8CD9F2"]
        img2.created = ago(200)

        let all = [v, n, q, img, link, v2, article, img2]
        for it in all {
            it.enriched = true
            Tagger.retag(it)
            context.insert(it)
        }
        context.insert(Space(name: "To-do", query: "is:todo", symbol: "checklist"))
        context.insert(Space(name: "Inspiration", query: "type:image", symbol: "paintpalette"))
        context.insert(Space(name: "Voice notes", query: "type:voice", symbol: "waveform"))
        try? context.save()
    }

    private static func gradientImage(_ colors: [UIColor], size: CGSize) -> (String, Double)? {
        let img = UIGraphicsImageRenderer(size: size).image { ctx in
            let cg = ctx.cgContext
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map(\.cgColor) as CFArray, locations: nil)!
            cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
            UIColor.white.withAlphaComponent(0.18).setFill()
            cg.fillEllipse(in: CGRect(x: size.width * 0.55, y: size.height * 0.12, width: size.width * 0.3, height: size.width * 0.3))
        }
        guard let data = img.jpegData(compressionQuality: 0.85), let name = Media.save(data, ext: "jpg") else { return nil }
        return (name, size.width / size.height)
    }
}
