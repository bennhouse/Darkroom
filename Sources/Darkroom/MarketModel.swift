import DarkroomCore
import Foundation
import ScovaCore
import SwiftUI

enum SourceState: Equatable {
    case idle
    case running(Int)
    case done(Int)
    case failed(String)
    /// The site shows a human check: the user solves it in the site's own page.
    case verify
    /// eBay without API keys: only the link to the site.
    case linkOnly
}

enum MarketSort: String, CaseIterable {
    case relevance, cheap, expensive, recent
    var title: String {
        switch self {
        case .relevance: "Pertinenza"
        case .cheap: "Prezzo crescente"
        case .expensive: "Prezzo decrescente"
        case .recent: "Più recenti"
        }
    }
}

/// Price summary of a search: the clean private listings, the shops, the new price.
struct PriceStats: Equatable {
    var low: Double?
    var p25: Double?
    var median: Double?
    var p75: Double?
    var count = 0
}

/// One search over JuzaPhoto (sheet and its own used market), the shops (MPB, RCE Foto) and the
/// private marketplaces (Subito, Vinted, eBay in the EU). Shops and marketplaces run at once.
@MainActor
final class MarketModel: ObservableObject {
    static let shared = MarketModel()

    let browser = VintedBrowser()

    @Published var query = ""
    @Published var focusSearch = false
    /// The search the results belong to.
    @Published private(set) var active: String?
    @Published private(set) var running = false

    @Published var juza: JuzaProduct?
    @Published private(set) var candidates: [JuzaProduct] = []
    @Published private(set) var sheet: JuzaSheet?
    @Published private(set) var shops: [ShopOffer] = []
    @Published private(set) var listings: [Listing] = []
    @Published private(set) var status: [Site: SourceState] = [:]
    @Published private(set) var stats = PriceStats()
    @Published private(set) var capped: Set<Site> = []

    @Published var verification: Site?
    @Published var sort: MarketSort = .relevance
    @Published var cleanOnly = true
    @Published var hidden: Set<Site> = []
    /// "Negozi" filter off: shop offers (MPB, RCE) and professional sellers left out of the listings.
    @Published var hideShops = false
    @Published private(set) var recent: [String] = UserDefaults.standard.stringArray(forKey: "recentSearches") ?? []

    static let order: [Site] = [.juza, .mpb, .rce, .subito, .vinted, .ebay]
    /// The site filters next to the search box; MPB and RCE go under the one "Negozi" filter.
    static let siteChips: [Site] = [.juza, .subito, .vinted, .ebay]

    /// A search that names no single product ("tamron"): the products it could mean, to pick from.
    @Published private(set) var pick: [JuzaProduct]?
    /// The picker shows only the lenses made for the body's mount.
    @Published var pickMountOnly = true
    /// Lens slugs per brand made for the body's mount (JuzaPhoto's mount filter); missing while loading.
    @Published private(set) var mountLenses: [String: Set<String>] = [:]
    @Published private(set) var mountLoading = false

    private var task: Task<Void, Never>?
    private var counts: [Site: Int] = [:]
    private var holding = false
    private var holdTask: Task<Void, Never>?

    // MARK: Running

    /// A search from the bar or a list. With a product (`slug`) it runs at once; text that names
    /// exactly one catalogue product runs on it; anything broader opens the picker first.
    func run(_ text: String, slug: String? = nil) {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        if slug != nil { start(q, slug: slug); return }
        task?.cancel()
        query = q
        active = q
        running = true
        task = Task { [weak self] in
            guard let self else { return }
            let catalog = await self.loadedCatalog()
            guard !Task.isCancelled, self.active == q else { return }
            let n = JuzaClient.normalize(q)
            if let exact = catalog.first(where: {
                JuzaClient.normalize($0.name) == n || JuzaClient.normalize($0.marketQuery) == n
            }) {
                self.start(q, slug: exact.slug)
                return
            }
            let found = JuzaClient.rank(catalog, query: q, limit: 400)
            if found.count == 1 {
                self.start(q, slug: found[0].slug)
            } else if found.isEmpty {
                self.start(q, slug: nil)
            } else {
                self.showPick(q, found)
            }
        }
    }

    /// Searches the text without a product sheet (from the picker's last row).
    func runText(_ q: String) { start(q, slug: nil, textOnly: true) }

    private func showPick(_ q: String, _ found: [JuzaProduct]) {
        running = false
        juza = nil
        sheet = nil
        shops = []
        listings = []
        stats = PriceStats()
        status = [:]
        pick = found
        prefetchMounts(for: found)
    }

    /// The body's mount, as JuzaPhoto writes it ("Sony E").
    var bodyMount: String? { AppModel.shared.sheet(for: AppModel.shared.primaryBody)?.value("Mount") }

    /// Whether a lens is made for the body's mount: nil when unknown (no filter, or still loading).
    func fitsBody(_ p: JuzaProduct) -> Bool? {
        guard p.kind == .lens, bodyMount.flatMap(JuzaClient.mountKey) != nil, let set = mountLenses[p.brand] else { return nil }
        // A brand with no lens for the body's mount (Nikon, Canon for a Sony body): the search
        // names it on purpose, e.g. for a friend's camera, so its lenses are not hidden.
        if set.isEmpty { return nil }
        return set.contains(p.slug)
    }

    /// The picker's rows: bodies and the lenses that fit (or all, with the filter off).
    var pickVisible: [JuzaProduct] {
        guard let pick else { return [] }
        guard pickMountOnly else { return pick }
        let fitting = pick.filter { fitsBody($0) != false }
        return fitting.isEmpty ? pick : fitting
    }

    /// Fetches which lenses of the listed brands fit the body (cached; one page per brand).
    func prefetchMounts(for list: [JuzaProduct]) {
        guard let mount = bodyMount.flatMap(JuzaClient.mountKey) else { return }
        var brands: [String] = []
        for p in list where p.kind == .lens && mountLenses[p.brand] == nil && !brands.contains(p.brand) { brands.append(p.brand) }
        guard !brands.isEmpty, !mountLoading else { return }
        mountLoading = true
        Task { [weak self] in
            for b in brands.prefix(10) {
                guard let set = try? await JuzaClient.shared.lenses(brand: b, mount: mount) else { continue }
                self?.mountLenses[b] = set
            }
            self?.mountLoading = false
        }
    }

    private func loadedCatalog() async -> [JuzaProduct] {
        var catalog = AppModel.shared.catalog
        if catalog.isEmpty {
            catalog = await JuzaClient.shared.cachedCatalog()
            if AppModel.shared.catalog.isEmpty { AppModel.shared.catalog = catalog }
        }
        return catalog
    }

    private func start(_ text: String, slug: String?, textOnly: Bool = false) {
        var q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return }
        // A full catalogue name makes a poor marketplace search: use the short form.
        if let slug, let p = AppModel.shared.catalog.first(where: { $0.slug == slug }),
           JuzaClient.normalize(q) == JuzaClient.normalize(p.name) {
            q = p.marketQuery
        }
        task?.cancel()
        pick = nil
        query = q
        active = q
        remember(q)

        juza = nil
        candidates = []
        sheet = nil
        shops = []
        listings = []
        stats = PriceStats()
        capped = []
        counts = [:]
        let keys = Keychain.ebayKeys
        status = [.juza: .running(0), .mpb: .running(0), .rce: .running(0), .subito: .running(0), .vinted: .running(0),
                  .ebay: keys == nil ? .linkOnly : .running(0)]
        running = true

        task = Task { [weak self] in
            await self?.resolveJuza(q, slug: slug, textOnly: textOnly)
            let juzaSlug = self?.juza?.slug
            await withTaskGroup(of: Void.self) { group in
                group.addTask { await self?.loadJuza(juzaSlug) }
                group.addTask { await self?.loadRCE(q) }
                group.addTask { await self?.loadMPB(q) }
                group.addTask { await self?.loadMarkets(q, keys: keys) }
            }
            guard let self, !Task.isCancelled else { return }
            self.running = false
            self.record()
        }
    }

    /// The JuzaPhoto product the search is about: the one asked for, else the best catalogue match.
    /// The catalogue may still be loading from disk at launch: then it is read here.
    private func resolveJuza(_ q: String, slug: String?, textOnly: Bool) async {
        let catalog = await loadedCatalog()
        guard active == q else { return }
        candidates = JuzaClient.rank(catalog, query: q, limit: 6)
        if textOnly { juza = nil; return }
        if let slug {
            juza = catalog.first { $0.slug == slug } ?? candidates.first { $0.slug == slug }
            if juza == nil, let g = AppModel.shared.library.gear.first(where: { $0.juzaSlug == slug }) {
                juza = JuzaProduct(slug: slug, name: g.name, kind: g.kind, brand: g.brand ?? "")
            }
        } else {
            juza = candidates.first
        }
    }

    /// Picks another JuzaPhoto product for the same search ("non è questo").
    func choose(_ p: JuzaProduct) {
        juza = p
        sheet = nil
        status[.juza] = .running(0)
        Task { await loadJuza(p.slug) }
    }

    /// Back to the start page (recent searches, wish list): the search stops and its results go.
    func close() {
        task?.cancel()
        running = false
        active = nil
        pick = nil
        query = ""
        juza = nil
        candidates = []
        sheet = nil
        shops = []
        listings = []
        stats = PriceStats()
        status = [:]
        capped = []
        counts = [:]
        focusSearch = true
    }

    func cancel() {
        task?.cancel()
        running = false
        for (s, st) in status { if case .running(let n) = st { status[s] = .done(n) } }
    }

    private func loadJuza(_ slug: String?) async {
        guard let slug else { status[.juza] = .done(0); return }
        do {
            let s = try await JuzaClient.shared.sheet(slug)
            guard juza?.slug == slug else { return }
            sheet = s
            status[.juza] = .done(s.used.count)
        } catch {
            if juza?.slug == slug { status[.juza] = .failed("Scheda non raggiungibile") }
        }
    }

    private func loadRCE(_ q: String) async {
        do {
            let offers = ShopParser.relevant(try await Shops.rce(q), plan: QueryPlan(q))
            guard active == q, !Task.isCancelled else { return }
            shops.append(contentsOf: offers)
            status[.rce] = .done(offers.reduce(0) { $0 + ($1.count ?? 1) })
        } catch {
            if active == q { status[.rce] = .failed("Non raggiungibile") }
        }
    }

    private func loadMPB(_ q: String) async {
        do {
            let offers = ShopParser.relevant(try await Shops.mpb(q, browser: browser), plan: QueryPlan(q))
            guard active == q, !Task.isCancelled else { return }
            shops.insert(contentsOf: offers, at: 0)
            status[.mpb] = .done(offers.reduce(0) { $0 + ($1.count ?? 1) })
        } catch SiteError.needsVerification {
            if active == q { status[.mpb] = .verify }
        } catch is CancellationError {
        } catch {
            if active == q { status[.mpb] = .failed("Non raggiungibile") }
        }
    }

    private func loadMarkets(_ q: String, keys: EbayAuth.Keys?) async {
        var sources: [any MarketplaceSource] = [SubitoSource(), VintedSource(browser: browser)]
        if let keys { sources.append(EbaySource(auth: EbayAuth(keys: keys))) }
        var options = SearchOptions()
        // Photo gear: a few pages are plenty; the alias pass still runs.
        options.maxPages = [.subito: 4, .vinted: 2, .ebay: 3]
        options.maxListingsPerSite = 250
        let result = await SearchEngine(options: options).run(QueryPlan(q), sources: sources) { ev in
            Task { @MainActor in MarketModel.shared.handle(ev, query: q) }
        }
        guard active == q, !Task.isCancelled else { return }
        let maker = juza?.kind == .lens ? juza?.brand : nil
        listings = result.listings.filter { !Self.namesOtherMaker($0.title, product: maker) }
        capped = result.cappedSites
        for s in sources.map(\.site) {
            if let f = result.failures[s] {
                if case .needsVerification = f { status[s] = .verify } else { status[s] = .failed(Self.short(f)) }
            } else {
                status[s] = .done(result.listings.filter { $0.site == s && $0.match >= .variant }.count)
            }
        }
        stats = Self.stats(listings.filter { Self.isClean($0) && $0.isBusiness != true })
    }

    private func handle(_ ev: SearchEvent, query q: String) {
        guard active == q else { return }
        if case .page(let site, _, _, _, let relevant, _) = ev {
            counts[site, default: 0] += relevant
            if case .running = status[site] { status[site] = .running(counts[site] ?? 0) }
        }
    }

    private static func short(_ e: SiteError) -> String {
        switch e {
        case .blocked(_, let s): "Bloccato (HTTP \(s))"
        case .badResponse: "Risposta non valida"
        case .notConfigured(_, let why): why.prefix(1).uppercased() + why.dropFirst()
        case .needsVerification: "Serve una verifica"
        }
    }

    // MARK: Results

    /// A listing that is the product, not an accessory, not broken, with a price.
    /// Lens makers that make no cameras: when a listing names one of them and the product is from
    /// someone else, it is another lens ("Samyang 85 1.8 per Sony" for a Sony FE 85 1.8). Camera
    /// brands are left out, since they stand for the mount in a title ("Tamron 28-75 per Sony").
    static let lensOnlyMakers: Set<String> = [
        "tamron", "sigma", "samyang", "rokinon", "tokina", "viltrox", "7artisans", "ttartisan", "laowa", "venus",
        "voigtlander", "meike", "lighdow", "yongnuo", "mitakon", "zhongyi", "irix", "kenko", "vivitar", "sirui",
        "brightin", "pergear", "kamlan", "neewer", "meyer", "walimex", "opteka", "rollei", "soligor", "jintu", "thypoch", "astrhori", "dzofilm",
    ]

    static func namesOtherMaker(_ title: String, product brand: String?) -> Bool {
        guard let brand else { return false }
        let own = TextNormalizer.tokens(brand)
        return TextNormalizer.tokens(title).contains { lensOnlyMakers.contains($0) && !own.contains($0) }
    }

    static func isClean(_ l: Listing) -> Bool {
        l.match >= .variant && l.flags.isEmpty && l.price != nil
            && !TraitDetector.traits(of: l).contains(where: \.isProblem)
    }

    static func stats(_ list: [Listing]) -> PriceStats {
        let p = list.compactMap { $0.price?.amount }.filter { $0 > 0 }.sorted()
        guard !p.isEmpty else { return PriceStats() }
        func q(_ f: Double) -> Double { p[min(p.count - 1, max(0, Int((Double(p.count - 1) * f).rounded())))] }
        return PriceStats(low: p.first, p25: q(0.25), median: q(0.5), p75: q(0.75), count: p.count)
    }

    /// The listings to show, with the filters and the order chosen.
    var visible: [Listing] {
        // JuzaPhoto's own market and the shops first: they name the exact product.
        var l = juzaListings + shopListings + listings.filter { !hidden.contains($0.site) }
        if hideShops { l = l.filter { $0.isBusiness != true } }
        if cleanOnly { l = l.filter(Self.isClean) } else { l = l.filter { $0.match >= .description } }
        switch sort {
        case .relevance: break
        case .cheap: l.sort { ($0.price?.amount ?? .infinity) < ($1.price?.amount ?? .infinity) }
        case .expensive: l.sort { ($0.price?.amount ?? 0) > ($1.price?.amount ?? 0) }
        case .recent: l.sort { ($0.postedAt ?? .distantPast) > ($1.postedAt ?? .distantPast) }
        }
        return l
    }

    var visibleShops: [ShopOffer] {
        let s = shops.filter { !hidden.contains($0.site) }
        return s.filter(fitsMount) + s.filter { !fitsMount($0) }
    }

    var juzaUsed: [JuzaUsed] { hidden.contains(.juza) ? [] : (sheet?.used ?? []) }

    /// JuzaPhoto market ads as listings, so they sit in the same grid as the others.
    private var juzaListings: [Listing] {
        let name = sheet?.name ?? juza?.name ?? active ?? ""
        return juzaUsed.map { u in
            Listing(id: "juza:" + u.url.absoluteString, site: .juza, title: name, price: Money(amount: u.price),
                    url: u.url, imageURLs: u.image.map { [$0] } ?? [], location: u.seller, isBusiness: false)
        }
    }

    /// Shop offers (MPB, RCE) as listings marked "Negozio". A lens for another mount is not clean.
    private var shopListings: [Listing] {
        // Shops answer the search words ("nikon 50 1.8"), which also fit other models (an AF
        // Nikkor 50mm f/1.8): with a product chosen, only offers named for it count as clean.
        let plan = (sheet?.name ?? juza?.name).map { QueryPlan($0) }
        return visibleShops.map { o in
            var parts: [String] = []
            if o.isModel, let n = o.count { parts.append(n == 1 ? "1 disponibile" : "\(n) disponibili") }
            if let c = o.condition { parts.append(c) }
            if let st = o.store { parts.append(st) }
            var l = Listing(id: o.id, site: o.site, title: o.name, price: o.minPrice.map { Money(amount: $0) },
                            url: o.url, imageURLs: o.image.map { [$0] } ?? [],
                            condition: parts.isEmpty ? nil : parts.joined(separator: " · "), isBusiness: true)
            if !fitsMount(o) { l.match = .description }
            if let plan {
                let name = o.name.range(of: " - ", options: .backwards).map { String(o.name[..<$0.lowerBound]) } ?? o.name
                if (plan.match(title: name, description: nil) ?? .weak) < .variant { l.match = .description }
            }
            return l
        }
    }

    /// The brand of the main body's mount ("Sony" for "Sony E"): lens offers for another mount
    /// ("Attacco Nikon Z") go after, and stay out of the price range.
    private var mountBrand: String? {
        AppModel.shared.sheet(for: AppModel.shared.primaryBody)?.value("Mount")?.split(separator: " ").first.map(String.init)
    }

    func fitsMount(_ o: ShopOffer) -> Bool {
        guard let b = mountBrand, let r = o.name.range(of: "Attacco ", options: .caseInsensitive) else { return true }
        return o.name[r.upperBound...].localizedCaseInsensitiveContains(b)
    }

    /// Lowest and highest price among the shops of one site (models give a range).
    func shopRange(_ site: Site) -> ClosedRange<Double>? {
        let all = shops.filter { $0.site == site }
        let fitting = all.filter(fitsMount)
        let o = fitting.isEmpty ? all : fitting
        let lows = o.compactMap { $0.minPrice }
        let highs = o.compactMap { $0.maxPrice ?? $0.minPrice }
        guard let lo = lows.min(), let hi = highs.max() else { return nil }
        return lo...max(lo, hi)
    }

    /// Wish list: the last prices of a wished item, saved after each search.
    private func record() {
        guard let q = active else { return }
        let lib = AppModel.shared.library
        let name = juza?.name.lowercased()
        let wish = lib.wishlist.first {
            $0.query.lowercased() == q.lowercased() || ($0.juzaSlug != nil && $0.juzaSlug == juza?.slug) || $0.query.lowercased() == name
        }
        guard let wish else { return }
        let shopLow = shops.compactMap(\.minPrice).min()
        let low = [stats.low, shopLow].compactMap { $0 }.min()
        AppModel.shared.recordPrices(query: wish.query, low: low, median: stats.median, newPrice: sheet?.price)
    }

    private func remember(_ q: String) {
        recent.removeAll { $0.lowercased() == q.lowercased() }
        recent.insert(q, at: 0)
        recent = Array(recent.prefix(10))
        UserDefaults.standard.set(recent, forKey: "recentSearches")
    }

    func forget(_ q: String) {
        recent.removeAll { $0 == q }
        UserDefaults.standard.set(recent, forKey: "recentSearches")
    }

    // MARK: Verification

    /// While the user solves a check, searches wait instead of taking the page away.
    func holdForVerification() {
        guard !holding else { return }
        holding = true
        let b = browser
        holdTask = Task { try? await b.holdForUser() }
        browser.setLight(false)
    }

    func releaseVerification() {
        guard holding else { return }
        holding = false
        let b = browser, hold = holdTask
        holdTask = nil
        b.setLight(true)
        Task { await hold?.value; b.releaseFromUser() }
    }

    func verificationDone() {
        releaseVerification()
        verification = nil
        if let q = active { run(q, slug: juza?.slug) }
    }
}
