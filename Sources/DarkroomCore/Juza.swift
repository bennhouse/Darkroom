import Foundation

/// JuzaPhoto (juzaphoto.com): the Italian archive of cameras and lenses, with full spec sheets,
/// user ratings, reviews, product photos and its own used market. Plain HTML, no bot check; read
/// politely (one request at a time with a pause) and cached on disk.
public enum GearKind: String, Codable, CaseIterable, Sendable {
    case body, lens, accessory

    public var title: String {
        switch self {
        case .body: "Corpi"
        case .lens: "Obiettivi"
        case .accessory: "Accessori"
        }
    }

    public var singular: String {
        switch self {
        case .body: "Corpo"
        case .lens: "Obiettivo"
        case .accessory: "Accessorio"
        }
    }
}

/// One product of the catalogue (a box on a brand page).
public struct JuzaProduct: Codable, Hashable, Identifiable, Sendable {
    public var slug: String
    public var name: String
    public var kind: GearKind
    public var brand: String
    /// Brand page heading the product sits under ("Grandangolari", "Fotocamere fuori produzione").
    public var group: String?
    public var rating: Double?
    public var opinions: Int?
    /// Camera line, e.g. "FF, 33 MP, 3000 € (2025)".
    public var summary: String?
    /// Launch or current price shown on the brand page.
    public var price: Double?

    public init(slug: String, name: String, kind: GearKind, brand: String, group: String? = nil,
                rating: Double? = nil, opinions: Int? = nil, summary: String? = nil, price: Double? = nil) {
        self.slug = slug; self.name = name; self.kind = kind; self.brand = brand; self.group = group
        self.rating = rating; self.opinions = opinions; self.summary = summary; self.price = price
    }

    public var id: String { slug }
    public var pageURL: URL { JuzaClient.pageURL(slug) }
    public var thumbURL: URL { JuzaClient.photoURL(slug, size: .small) }
    /// What to type into a marketplace: lens names lose the maker's technology letters, which
    /// sellers rarely write ("Tamron 28-75mm f/2.8 Di III VXD G2" -> "Tamron 28-75mm f/2.8 G2").
    public var marketQuery: String {
        guard kind == .lens else { return name }
        let keep: Set<String> = ["g2", "g", "gm", "ii", "iv", "art", "sport", "contemporary", "macro", "lab", "plena", "apo"]
        var out: [String] = []
        for (i, raw) in name.split(separator: " ").map(String.init).enumerated() {
            let t = raw.lowercased()
            if i == 0 || keep.contains(t)
                || HTML.first(#"^\d+(?:[.,]\d+)?(?:-\d+(?:[.,]\d+)?)?mm$"#, in: t) != nil
                || HTML.first(#"^f/?\d+(?:[.,]\d+)?(?:-\d+(?:[.,]\d+)?)?$"#, in: t) != nil {
                out.append(raw)
            }
        }
        guard out.count >= 2 else { return name }
        // A zoom with a distinguishing tag ("G2", "Art") is found best as "Tamron 28-75 G2":
        // sites search the words literally and sellers drop "mm" and the aperture.
        if let zoom = out.firstIndex(where: { $0.contains("-") && $0.lowercased().hasSuffix("mm") }),
           out.contains(where: { keep.contains($0.lowercased()) }) {
            out[zoom] = String(out[zoom].dropLast(2))
            out.removeAll { $0.lowercased().hasPrefix("f") && $0.dropFirst().first.map { $0 == "/" || $0.isNumber } == true }
        }
        return out.joined(separator: " ")
    }

    public var discontinued: Bool { group?.localizedCaseInsensitiveContains("fuori produzione") ?? false }
}

public struct SpecRow: Codable, Hashable, Sendable {
    public var label: String
    public var value: String
    /// The grey aside after the value ("pixel pitch 6.00 μm").
    public var note: String?
}

public struct SpecSection: Codable, Hashable, Sendable {
    public var title: String
    public var rows: [SpecRow]
}

public struct JuzaReview: Codable, Hashable, Sendable {
    public var author: String
    public var date: String
    public var pro: String?
    public var contro: String?
    public var text: String
}

/// A used item from JuzaPhoto's own market, as listed on the product page.
public struct JuzaUsed: Codable, Hashable, Sendable {
    public var seller: String
    public var price: Double
    public var url: URL
    public var image: URL?
}

/// The catalogue with every name normalized once. Ranking ~3500 products is then string compares
/// only (normalizing them each time, two regexes per name, took ~33 ms: too slow per keystroke).
public struct CatalogIndex: Sendable {
    struct Item: Sendable {
        let product: JuzaProduct
        let name: String
        let words: Set<String>
        let compact: String
        let nameOnly: String
    }
    let items: [Item]

    public init(_ list: [JuzaProduct]) {
        items = list.map { p in
            let name = JuzaClient.normalize(p.brand + " " + p.name)
            return Item(product: p, name: name, words: Set(name.split(separator: " ").map(String.init)),
                        compact: name.replacingOccurrences(of: " ", with: ""), nameOnly: JuzaClient.normalize(p.name))
        }
    }

    public var isEmpty: Bool { items.isEmpty }

    /// Every query word must be in the name (a whole word scores more than a part of one).
    public func rank(_ query: String, kind: GearKind? = nil, limit: Int = 30) -> [JuzaProduct] {
        let q = JuzaClient.normalize(query)
        let words = q.split(separator: " ").map(String.init)
        guard !words.isEmpty else { return [] }
        var scored: [(JuzaProduct, Int)] = []
        for it in items where kind == nil || it.product.kind == kind {
            var score = 0
            var all = true
            for w in words {
                if it.words.contains(w) { score += 3 }
                else if it.compact.contains(w) { score += 1 }
                else { all = false; break }
            }
            guard all else { continue }
            if it.nameOnly == q || it.name == q { score += 10 }
            if !it.product.discontinued { score += 1 }
            score += min(3, (it.product.opinions ?? 0) / 20)
            scored.append((it.product, score * 1000 - it.name.count))
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }
}

/// A product page: everything Darkroom shows about one model.
public struct JuzaSheet: Codable, Hashable, Sendable {
    public var slug: String
    public var name: String
    public var intro: String?
    /// "Il prezzo attuale è ..." (new, from Juza's shop links).
    public var price: Double?
    public var rating: Double?
    public var ratingCount: Int?
    public var sections: [SpecSection]
    public var photos: [URL]
    public var reviews: [JuzaReview]
    public var used: [JuzaUsed]
    /// Mounts the lens is made for ("Sony E", "Nikon Z"), from the page's compatibility notes.
    public var mounts: [String]?
    public var fetchedAt: Date

    public var pageURL: URL { JuzaClient.pageURL(slug) }
    public var rows: [SpecRow] { sections.flatMap(\.rows) }

    public func value(_ label: String) -> String? {
        rows.first { $0.label.caseInsensitiveCompare(label) == .orderedSame }?.value
    }

    public var isLens: Bool { value("Focale") != nil }

    /// "650 g" -> 650.
    public var weightGrams: Double? {
        guard let w = value("Peso"), let n = HTML.first(#"([\d.,]+)\s*g"#, in: w)?.first else { return nil }
        return HTML.euros(n)
    }

    /// "28-75 mm" -> 28...75, "16 mm" -> 16...16.
    public var focalRange: ClosedRange<Double>? {
        guard let f = value("Focale"), let g = HTML.first(#"([\d.]+)\s*(?:-\s*([\d.]+))?\s*mm"#, in: f),
              let a = Double(g[0]) else { return nil }
        let b = Double(g[1]) ?? a
        return min(a, b)...max(a, b)
    }

    public var maxAperture: String? { value("Diaframma Max.") }
    public var year: String? { value("Produzione") }

    /// The few numbers that describe the model at a glance, in order.
    public var keyFacts: [(String, String)] {
        var out: [(String, String)] = []
        if isLens {
            if let f = value("Focale") { out.append(("Focale", f)) }
            if let a = maxAperture { out.append(("Diaframma", "f/" + a)) }
            if let s = value("Stabilizzazione"), s == "Si" { out.append(("Stabilizzato", "Sì")) }
            if let d = value("Diametro filtri") { out.append(("Filtri", d + " mm")) }
            if let m = value("Min. distanza fuoco") { out.append(("Min. fuoco", m.replacingOccurrences(of: " metri", with: " m"))) }
        } else {
            if let r = value("Risoluzione") { out.append(("Sensore", r.replacingOccurrences(of: "megapixels", with: "MP"))) }
            if let f = value("Formato") { out.append(("Formato", f.components(separatedBy: ",").first ?? f)) }
            if let iso = value("Sensibilità ISO") { out.append(("ISO", iso.replacingOccurrences(of: " ISO", with: ""))) }
            if let b = value("Raffica") { out.append(("Raffica", b.components(separatedBy: " x ").first ?? b)) }
            if let v = value("Modalità video") { out.append(("Video", v)) }
        }
        if let w = value("Peso") { out.append(("Peso", w)) }
        return out
    }
}

public enum PhotoSize: Sendable { case small, large, full }

public enum JuzaParser {
    /// Brand pages listed on an index page ("fotocamere_sony", "obiettivi_tamron").
    public static func brandPages(_ html: String, prefix: String) -> [String] {
        var seen = Set<String>()
        return HTML.matches(#"page=(\#(prefix)_[a-z0-9]+)"#, in: html).compactMap { m in
            let p = m[0]
            return seen.insert(p).inserted ? p : nil
        }
    }

    public static func brandName(page: String) -> String {
        let raw = page.components(separatedBy: "_").dropFirst().joined(separator: " ")
        let fixed: [String: String] = [
            "venuslaowa": "Laowa", "ttartisan": "TTArtisan", "7artisans": "7Artisans", "varie": "Altre marche",
            "voigtlander": "Voigtländer", "fujifilm": "Fujifilm",
        ]
        return fixed[raw] ?? raw.capitalized
    }

    /// Products on one brand page, with the heading each sits under.
    public static func brandProducts(_ html: String, kind: GearKind, brand: String) -> [JuzaProduct] {
        // Walk headings and product boxes in page order.
        let pattern = #"<h2>(.*?)</h2>|<div class="s_boxino_prodotto"><a href="recensione\.php\?l=it&amp;t=([^"&]+)"(.*?)(?=<div class="s_boxino_prodotto">|<h2>|</body>)|<a href="recensione\.php\?l=it&amp;t=([^"&]+)"><b>([^<]+)</b></a>\s*<span style="opacity:0\.7">\((\d{4})\)</span>"#
        var group: String?
        var out: [JuzaProduct] = []
        var seen = Set<String>()
        for m in HTML.matches(pattern, in: html) {
            if !m[0].isEmpty { group = HTML.text(m[0]); continue }
            if !m[3].isEmpty {
                // Older models: a plain link with the year.
                guard seen.insert(m[3]).inserted else { continue }
                out.append(JuzaProduct(slug: m[3], name: HTML.text(m[4]), kind: kind, brand: brand, group: group ?? "Fuori produzione",
                                       rating: nil, opinions: nil, summary: m[5], price: nil))
                continue
            }
            let slug = m[1], body = m[2]
            guard !slug.isEmpty, seen.insert(slug).inserted else { continue }
            guard let name = HTML.first(#"<b>(.*?)</b>"#, in: body).map({ HTML.text($0[0]) }), !name.isEmpty else { continue }
            var rating: Double?, opinions: Int?, summary: String?, price: Double?
            if let r = HTML.first(#"<b>([\d.]+)</b>\s*-\s*(\d+)\s*opinion"#, in: body) {
                rating = Double(r[0]); opinions = Int(r[1])
            }
            let small = HTML.matches(#"<span style="font-size:12px">(.*?)</span>\s*</div>"#, in: body).map { HTML.text($0[0]) }
            for s in small {
                if kind == .body, s.range(of: #"MP|€"#, options: .regularExpression) != nil, !s.contains("opinion") {
                    summary = s
                    if let p = HTML.first(#"([\d.]+)\s*€"#, in: s) { price = HTML.euros(p[0]) }
                } else if let p = HTML.first(#"\(([\d.]+)\s*€\)"#, in: s) {
                    price = HTML.euros(p[0])
                }
            }
            out.append(JuzaProduct(slug: slug, name: name, kind: kind, brand: brand, group: group,
                                   rating: rating, opinions: opinions, summary: summary, price: price))
        }
        return out
    }

    public static func sheet(_ html: String, slug: String) -> JuzaSheet {
        let name = HTML.first(#"<h1>(.*?)\s*:\s*Caratteristiche"#, in: html).map { HTML.text($0[0]) }
            ?? slug.replacingOccurrences(of: "_", with: " ")

        // Spec table: section headings and label/value rows.
        var sections: [SpecSection] = []
        if let table = HTML.first(#"<table class="s_tabella_caratteristiche">(.*?)</table>"#, in: html)?.first {
            let rowPattern = #"<td colspan="2"\s*><br><span style="font-size:16px">(.*?)</span>|<tr><td><b>(.*?)</b></td>\s*<td>(.*?)</td>"#
            for m in HTML.matches(rowPattern, in: table) {
                if !m[0].isEmpty {
                    sections.append(SpecSection(title: HTML.text(m[0]), rows: []))
                    continue
                }
                var valueHTML = m[2]
                var note: String?
                if let aside = HTML.first(#"<span style="font-size:12px; opacity:0\.7">\s*\(?(.*?)\)?\s*</span>"#, in: valueHTML) {
                    let t = HTML.text(aside[0]).trimmingCharacters(in: CharacterSet(charactersIn: "() "))
                    note = t.isEmpty ? nil : t
                    valueHTML = valueHTML.replacingOccurrences(of: #"<span style="font-size:12px; opacity:0\.7">.*?</span>"#, with: "", options: .regularExpression)
                }
                var value = HTML.text(valueHTML)
                value = value.replacingOccurrences(of: #"\s*\(clicca qui[^)]*\)"#, with: "", options: .regularExpression)
                if sections.isEmpty { sections.append(SpecSection(title: "Caratteristiche", rows: [])) }
                sections[sections.count - 1].rows.append(SpecRow(label: HTML.text(m[1]), value: value, note: note))
            }
            sections.removeAll { $0.rows.isEmpty }
        }

        // Intro paragraph ending with the current price, and the rating line after it.
        var intro: String?, price: Double?
        if let p = HTML.first(#"Il prezzo attuale (?:è|&egrave;) <b>(?:<a[^>]*>)?([\d.,]+)\s*&euro;"#, in: html) {
            price = HTML.euros(p[0])
        }
        if let p = HTML.first(#"<link itemprop="image"[^>]*/>(.*?)Il prezzo attuale"#, in: html)
            ?? HTML.first(#"<div itemscope itemtype="https://schema.org/Product"\s*>(?:<meta[^>]*>\s*)*(.*?)Il prezzo attuale"#, in: html) {
            let t = HTML.text(p[0])
            intro = t.count > 20 && t.count < 1200 ? t : nil
        }
        let ratingCount = HTML.first(#"<span itemprop="ratingCount">\s*(\d+)</span>"#, in: html).flatMap { Int($0[0]) }
        let rating = HTML.first(#"<span itemprop="ratingValue">([\d.]+)</span>"#, in: html).flatMap { Double($0[0]) }

        // Photos: the 1200 px front view first, then the other angles at full size.
        var photos: [URL] = []
        var seenPhoto = Set<String>()
        for m in HTML.matches(#"shared_files/recensioni/([A-Za-z0-9_.\-]+?)(_s)?\.jpg"#, in: html) {
            let base = m[0]
            guard base.hasPrefix(slug), !base.hasSuffix("_1200px") else { continue }
            if seenPhoto.insert(base).inserted, let u = URL(string: "https://www.juzaphoto.com/shared_files/recensioni/\(base).jpg") {
                photos.append(u)
            }
        }
        if let main = photos.firstIndex(where: { $0.lastPathComponent == "\(slug).jpg" }) {
            photos.remove(at: main)
        }
        photos.insert(JuzaClient.photoURL(slug, size: .large), at: 0)

        // Reviews: author, date, pro, contro, text.
        var reviews: [JuzaReview] = []
        let plain = reviewText(html)
        let reviewPattern = #"\n ?([^\n]{2,40}) \n inviato il ([^\n]+?) \n Pro: ([^\n]*)\n Contro: ([^\n]*)\n Opinione: ([^\n]+)"#
        for m in HTML.matches(reviewPattern, in: plain, options: []).prefix(12) {
            reviews.append(JuzaReview(author: m[0].trimmingCharacters(in: .whitespaces), date: m[1].trimmingCharacters(in: .whitespaces),
                                      pro: m[2].trimmingCharacters(in: .whitespaces).nilIfEmpty,
                                      contro: m[3].trimmingCharacters(in: .whitespaces).nilIfEmpty,
                                      text: m[4].trimmingCharacters(in: .whitespaces)))
        }

        // Juza's own used market box.
        var used: [JuzaUsed] = []
        if let box = HTML.first(#"<div id="box_mercatino_juza"(.*?)Mostra tutti gli annunci"#, in: html)?.first {
            let p = #"background-image: url\('([^']+)'\).*?<div class="s_upper_label"[^>]*>di (.*?)</div>\s*<a href="(topic2\.php\?l=it&amp;t=\d+)".*?<b>([\d.,]+)\s*&euro;"#
            for m in HTML.matches(p, in: box) {
                guard let url = URL(string: "https://www.juzaphoto.com/" + HTML.decode(m[2])), let price = HTML.euros(m[3]) else { continue }
                used.append(JuzaUsed(seller: HTML.text(m[1]), price: price, url: url,
                                     image: URL(string: "https://www.juzaphoto.com/" + m[0])))
            }
        }

        var mounts: [String] = []
        for m in HTML.matches(#"<b>([^<]{2,30})</b>: l'obiettivo è compatibile"#, in: html) {
            let t = HTML.text(m[0])
            if !mounts.contains(t) { mounts.append(t) }
        }
        return JuzaSheet(slug: slug, name: name, intro: intro, price: price, rating: rating, ratingCount: ratingCount,
                         sections: sections, photos: photos, reviews: reviews, used: used,
                         mounts: mounts.isEmpty ? nil : mounts, fetchedAt: Date())
    }

    /// The review block as lines of text (same shape the parser above expects).
    static func reviewText(_ html: String) -> String {
        guard let start = html.range(of: "<a id=\"page_reviews\">") else { return "" }
        var s = String(html[start.lowerBound...])
        s = s.replacingOccurrences(of: "<script.*?</script>", with: "", options: .regularExpression)
        s = s.replacingOccurrences(of: "<br\\s*/?>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "</(tr|div|p|li|h\\d|td)>", with: "\n", options: .regularExpression)
        s = s.replacingOccurrences(of: "<[^>]+>", with: " ", options: .regularExpression)
        s = HTML.decode(s)
        s = s.replacingOccurrences(of: "[ \\t]+", with: " ", options: .regularExpression)
        s = s.replacingOccurrences(of: "\\n\\s*\\n+", with: "\n", options: .regularExpression)
        return s
    }
}

extension String {
    var nilIfEmpty: String? { isEmpty ? nil : self }
}

/// Fetches and caches the catalogue (all brand pages, refreshed every 30 days) and spec sheets
/// (14 days). One request at a time, with a pause, to be gentle with a small independent site.
public actor JuzaClient {
    public static let shared = JuzaClient()

    public static func pageURL(_ slug: String) -> URL {
        URL(string: "https://www.juzaphoto.com/recensione.php?l=it&t=\(slug)")!
    }

    public static func photoURL(_ slug: String, size: PhotoSize) -> URL {
        let suffix = switch size { case .small: "_s"; case .large: "_1200px"; case .full: "" }
        return URL(string: "https://www.juzaphoto.com/shared_files/recensioni/\(slug)\(suffix).jpg")!
    }

    private let cacheDir: URL
    private var last = Date.distantPast
    private var catalogTask: Task<[JuzaProduct], Error>?
    public private(set) var catalog: [JuzaProduct] = []

    public init(cacheDir: URL? = nil) {
        let base = cacheDir ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("local.darkroom.Darkroom/juza", isDirectory: true)
        self.cacheDir = base
        try? FileManager.default.createDirectory(at: base.appendingPathComponent("sheets"), withIntermediateDirectories: true)
    }

    private func fetch(_ url: URL) async throws -> String {
        let wait = 0.7 + Double.random(in: 0...0.5) - Date().timeIntervalSince(last)
        if wait > 0 { try await Task.sleep(for: .seconds(wait)) }
        defer { last = Date() }
        return try await Net.page(url)
    }

    private var catalogFile: URL { cacheDir.appendingPathComponent("catalog.json") }

    /// The cached catalogue, if any, without touching the network.
    public func cachedCatalog() -> [JuzaProduct] {
        if !catalog.isEmpty { return catalog }
        if let data = try? Data(contentsOf: catalogFile), let list = try? JSONDecoder().decode([JuzaProduct].self, from: data) {
            catalog = list
        }
        return catalog
    }

    public func catalogAge() -> TimeInterval? {
        guard let d = (try? catalogFile.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate else { return nil }
        return Date().timeIntervalSince(d)
    }

    /// Loads the catalogue from the cache, or builds it from the brand pages (about 50 pages,
    /// a minute) when missing, older than 30 days or `refresh` is set. `progress` gets (done, total).
    public func loadCatalog(refresh: Bool = false, progress: (@Sendable (Int, Int) -> Void)? = nil) async throws -> [JuzaProduct] {
        if !refresh, !cachedCatalog().isEmpty, (catalogAge() ?? .infinity) < 30 * 86400 { return catalog }
        if let t = catalogTask { return try await t.value }
        let t = Task { try await buildCatalog(progress: progress) }
        catalogTask = t
        defer { catalogTask = nil }
        let list = try await t.value
        catalog = list
        if let data = try? JSONEncoder().encode(list) { try? data.write(to: catalogFile, options: .atomic) }
        return list
    }

    private func buildCatalog(progress: (@Sendable (Int, Int) -> Void)?) async throws -> [JuzaProduct] {
        let base = "https://www.juzaphoto.com/recensione.php?l=it&page="
        let camIndex = try await fetch(URL(string: base + "indexfotocamere")!)
        let lensIndex = try await fetch(URL(string: base + "indexobiettivi")!)
        let pages = JuzaParser.brandPages(camIndex, prefix: "fotocamere").map { ($0, GearKind.body) }
            + JuzaParser.brandPages(lensIndex, prefix: "obiettivi").map { ($0, GearKind.lens) }
        var all: [JuzaProduct] = []
        for (i, (page, kind)) in pages.enumerated() {
            try Task.checkCancellation()
            progress?(i, pages.count)
            guard let html = try? await fetch(URL(string: base + page)!) else { continue }
            all += JuzaParser.brandProducts(html, kind: kind, brand: JuzaParser.brandName(page: page))
        }
        progress?(pages.count, pages.count)
        guard all.count > 100 else { throw URLError(.cannotParseResponse) }
        return all
    }

    /// A spec sheet, from the cache when younger than 14 days (or when offline).
    public func sheet(_ slug: String, refresh: Bool = false) async throws -> JuzaSheet {
        let file = cacheDir.appendingPathComponent("sheets/\(slug).json")
        let cached = (try? Data(contentsOf: file)).flatMap { try? JSONDecoder().decode(JuzaSheet.self, from: $0) }
        if let cached, !refresh, Date().timeIntervalSince(cached.fetchedAt) < 14 * 86400 { return cached }
        do {
            let html = try await fetch(Self.pageURL(slug))
            let sheet = JuzaParser.sheet(html, slug: slug)
            guard !sheet.rows.isEmpty else { throw URLError(.cannotParseResponse) }
            if let data = try? JSONEncoder().encode(sheet) { try? data.write(to: file, options: .atomic) }
            return sheet
        } catch {
            if let cached { return cached }
            throw error
        }
    }

    /// JuzaPhoto's mount filter on brand pages ("Sony E" -> "sony_e"); nil for mounts it has no filter for.
    public static func mountKey(_ mount: String) -> String? {
        let k = mount.lowercased().replacingOccurrences(of: " ", with: "_")
        return ["sony_e", "nikon_z", "canon_rf", "fujifilm_x"].contains(k) ? k : nil
    }

    /// The lens page of a catalogue brand ("Laowa" -> "obiettivi_venuslaowa").
    public static func lensPage(brand: String) -> String {
        let fixed = ["Laowa": "venuslaowa", "Altre marche": "varie", "Voigtländer": "voigtlander"]
        return "obiettivi_" + (fixed[brand] ?? brand.lowercased().replacingOccurrences(of: " ", with: "_"))
    }

    /// Slugs of a brand's lenses made for a mount (`mountKey`), cached for 30 days.
    public func lenses(brand: String, mount: String) async throws -> Set<String> {
        let page = Self.lensPage(brand: brand)
        let dir = cacheDir.appendingPathComponent("mounts", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let file = dir.appendingPathComponent("\(page)-\(mount).json")
        let age = (try? file.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let age, Date().timeIntervalSince(age) < 30 * 86400,
           let data = try? Data(contentsOf: file), let set = try? JSONDecoder().decode(Set<String>.self, from: data) {
            return set
        }
        let url = URL(string: "https://www.juzaphoto.com/recensione.php?l=it&page=\(page)&mount=\(mount)")!
        let html = try await fetch(url)
        let set = Set(JuzaParser.brandProducts(html, kind: .lens, brand: brand).map(\.slug))
        if let data = try? JSONEncoder().encode(set) { try? data.write(to: file, options: .atomic) }
        return set
    }

    /// Catalogue products whose name matches `query`, best first.
    public func search(_ query: String, kind: GearKind? = nil, limit: Int = 30) -> [JuzaProduct] {
        Self.rank(cachedCatalog(), query: query, kind: kind, limit: limit)
    }

    public static func rank(_ list: [JuzaProduct], query: String, kind: GearKind? = nil, limit: Int = 30) -> [JuzaProduct] {
        CatalogIndex(list).rank(query, kind: kind, limit: limit)
    }

    public static func normalize(_ s: String) -> String {
        s.lowercased().folding(options: .diacriticInsensitive, locale: nil)
            .replacingOccurrences(of: "[^a-z0-9./]+", with: " ", options: .regularExpression)
            .replacingOccurrences(of: "f/", with: "f")
            .trimmingCharacters(in: .whitespaces)
    }
}
