import Foundation
import ScovaCore

/// A model sold used by a shop with a warranty (MPB, RCE Foto): the shops list models, each with
/// how many pieces they have and the price range, not single ads.
public struct ShopOffer: Codable, Hashable, Identifiable, Sendable {
    public var site: Site
    public var name: String
    public var url: URL
    public var image: URL?
    public var count: Int?
    public var minPrice: Double?
    public var maxPrice: Double?
    public var match: MatchKind?

    public init(site: Site, name: String, url: URL, image: URL?) {
        self.site = site
        self.name = name
        self.url = url
        self.image = image
    }
    /// Single pieces (RCE store items): condition, store, warranty.
    public var condition: String?
    public var store: String?
    public var warranty: String?

    public var isModel: Bool { (count ?? 0) != 1 || store == nil }
    public var id: String { site.rawValue + ":" + url.absoluteString }
}

public enum ShopParser {
    /// RCE Foto search results (server-rendered): models ("scheda-prodotto", with count and
    /// price range) and single pieces in a store ("store/<city>/prodotto", with price, condition,
    /// warranty and store).
    public static func rce(_ html: String) -> [ShopOffer] {
        var out: [ShopOffer] = []
        var seen = Set<String>()
        let blocks = html.components(separatedBy: "data-item-small>").dropFirst()
        for b in blocks {
            guard let href = HTML.first(#"href="(https://www\.rcefoto\.com/(?:scheda-prodotto|store/[^/"]+/prodotto)/[^"]+)""#, in: b)?.first,
                  let url = URL(string: href), seen.insert(href).inserted else { continue }
            let name = HTML.first(#"sn_items_product__title[^>]*>(.*?)</div>"#, in: b).map { HTML.text($0[0]) } ?? ""
            guard !name.isEmpty else { continue }
            let image = HTML.first(#"data-srcset="([^"\s]+)"#, in: b).flatMap { URL(string: $0[0]) }
            var o = ShopOffer(site: .rce, name: name, url: url, image: image)
            if href.contains("/scheda-prodotto/") {
                o.count = HTML.first(#"(\d+)\s+Disponibil"#, in: b).flatMap { Int($0[0]) }
                if let p = HTML.first(#"fw-bold text-gray-700">\s*([\d.,]+)\s*€(?:\s*-\s*([\d.,]+)\s*€)?"#, in: b) {
                    o.minPrice = HTML.euros(p[0]); o.maxPrice = p[1].isEmpty ? o.minPrice : HTML.euros(p[1])
                }
            } else {
                o.count = 1
                if let p = HTML.first(#"sn_product_ga_price[^>]*>\s*€\s*([\d.,]+)"#, in: b) {
                    o.minPrice = HTML.euros(p[0]); o.maxPrice = o.minPrice
                }
                o.condition = HTML.first(#"Condizione:\s*<strong>(.*?)</strong>"#, in: b).map { HTML.text($0[0]) }
                o.store = HTML.first(#"<span class="tx">(RCE Foto - [^<]+)</span>"#, in: b).map { HTML.text($0[0]) }
                o.warranty = HTML.first(#"__primary">\s*([^<]*garanzia[^<]*)<"#, in: b).map { HTML.text($0[0]) }
            }
            out.append(o)
        }
        return out
    }

    /// MPB search page data (`__NEXT_DATA__`): prices are in cents.
    public static func mpb(nextData json: String) -> [ShopOffer] {
        guard let data = json.data(using: .utf8), let root = try? JSONSerialization.jsonObject(with: data) else { return [] }
        var results: [[String: Any]] = []
        func walk(_ o: Any) {
            guard results.isEmpty else { return }
            if let d = o as? [String: Any] {
                if let r = d["results"] as? [[String: Any]], r.first?["modelName"] != nil { results = r; return }
                for v in d.values { walk(v) }
            } else if let a = o as? [Any] {
                for v in a { walk(v) }
            }
        }
        walk(root)
        func first(_ r: [String: Any], _ k: String) -> String? {
            ((r[k] as? [String: Any])?["values"] as? [Any])?.first.map { "\($0)" }
        }
        return results.compactMap { r in
            guard let name = first(r, "modelName"), let seg = first(r, "modelUrlSegment"),
                  let url = URL(string: "https://www.mpb.com/it-it/prodotto/\(seg)") else { return nil }
            let image = first(r, "modelImages").flatMap { URL(string: "https://www.mpb.com/media-service-img-cdn/width=572,quality=90,format=jpeg\($0)") }
            var o = ShopOffer(site: .mpb, name: name, url: url, image: image)
            o.count = first(r, "productPriceCount").flatMap { Int($0) }
            o.minPrice = first(r, "productPriceMinimum").flatMap { Double($0) }.map { $0 / 100 }
            o.maxPrice = first(r, "productPriceMaximum").flatMap { Double($0) }.map { $0 / 100 }
            return o
        }
    }

    /// Keeps the offers that are the product (by `QueryPlan.match` on the model name), best first.
    public static func relevant(_ offers: [ShopOffer], plan: QueryPlan) -> [ShopOffer] {
        // Match on the product name without MPB's mount suffix ("... - Attacco Sony FE"): a Zeiss
        // "for Sony" is not a Sony lens.
        var out = offers.map { o -> ShopOffer in
            var o = o
            let name = o.name.range(of: " - ", options: .backwards).map { String(o.name[..<$0.lowerBound]) } ?? o.name
            o.match = plan.match(title: name, description: nil)
            return o
        }
        out = out.filter { $0.match == .exact || $0.match == .variant }
        out.sort { a, b in
            if a.match != b.match { return (a.match ?? .weak) > (b.match ?? .weak) }
            if a.isModel != b.isModel { return a.isModel }
            if a.isModel { return (a.count ?? 0) > (b.count ?? 0) }
            return (a.minPrice ?? .infinity) < (b.minPrice ?? .infinity)
        }
        return out
    }
}

public enum Shops {
    public static func rceURL(_ query: String) -> URL {
        var c = URLComponents(string: "https://www.rcefoto.com/risultati-ricerca/")!
        c.queryItems = [.init(name: "rce_usato_modello_full", value: query)]
        return c.url!
    }

    public static func mpbURL(_ query: String) -> URL {
        var c = URLComponents(string: "https://www.mpb.com/it-it/cerca")!
        c.queryItems = [.init(name: "q", value: query)]
        return c.url!
    }

    public static func rce(_ query: String) async throws -> [ShopOffer] {
        let html = try await Net.page(rceURL(query))
        return ShopParser.rce(html)
    }

    /// Script run inside the MPB page: its embedded data once it is there.
    public static let mpbScript = "const n = document.getElementById('__NEXT_DATA__'); return n && n.textContent.includes('dehydratedState') ? n.textContent : null"

    @MainActor
    public static func mpb(_ query: String, browser: VintedBrowser) async throws -> [ShopOffer] {
        let json = try await browser.read(mpbURL(query), script: mpbScript, site: .mpb)
        return ShopParser.mpb(nextData: json)
    }

    /// eBay search in the browser, limited to the EU (for when the API keys are missing).
    public static func ebayWebURL(_ query: String) -> URL {
        var c = URLComponents(string: "https://www.ebay.it/sch/i.html")!
        // LH_PrefLoc=3: "Unione europea" in eBay.it's item location filter.
        c.queryItems = [.init(name: "_nkw", value: query), .init(name: "LH_PrefLoc", value: "3")]
        return c.url!
    }
}
