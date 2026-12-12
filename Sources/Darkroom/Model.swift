import AppKit
import DarkroomCore
import ScovaCore
import SwiftUI

enum Section: String, CaseIterable, Identifiable {
    case home, gear, archive, market
    var id: String { rawValue }
    var title: String {
        switch self {
        case .home: "Home"
        case .gear: "Attrezzatura"
        case .archive: "Archivio"
        case .market: "Mercato"
        }
    }
    var key: KeyEquivalent {
        switch self {
        case .home: "1"
        case .gear: "2"
        case .archive: "3"
        case .market: "4"
        }
    }
}

/// The app's state: the library on disk, what is selected, the JuzaPhoto sheets in use.
@MainActor
final class AppModel: ObservableObject {
    static let shared = AppModel()

    @Published var library: Library { didSet { scheduleSave() } }
    @Published var section: Section = .home
    @Published var selectedGear: UUID?
    @Published var selectedEntry: UUID?
    @Published var sheets: [String: JuzaSheet] = [:]
    @Published var sheetErrors: [String: String] = [:]
    @Published var showAddGear = false

    /// Catalogue download (first use, then once a month).
    @Published var catalog: [JuzaProduct] = [] { didSet { catalogIndex = CatalogIndex(catalog) } }
    /// The catalogue normalized once, for the completion's per-keystroke ranking.
    private(set) var catalogIndex = CatalogIndex([])
    @Published var catalogProgress: (Int, Int)?
    @Published var catalogError: String?

    private var saveTask: Task<Void, Never>?
    private var loading = Set<String>()

    init() {
        if let folder = ProcessInfo.processInfo.environment["DARKROOM_DATA"] {
            dataFolder = URL(fileURLWithPath: folder)
        } else {
            dataFolder = LibraryStore.folder
        }
        let opened = LibraryStore.open(from: dataFolder)
        library = opened ?? Seeds.library()
        selectedGear = library.gear.first(where: \.isPrimary)?.id ?? library.gear.first?.id
        selectedEntry = library.entries.first(where: \.pinned)?.id
        Task { catalog = await JuzaClient.shared.cachedCatalog() }
        for g in library.gear { if let s = g.juzaSlug { loadSheet(s) } }
        if opened == nil { save() }
    }

    let dataFolder: URL

    // MARK: Saving

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.save()
        }
    }

    /// Saves run one after the other, never out of order (an older copy must not land last).
    private static let saveQueue = DispatchQueue(label: "local.darkroom.Darkroom.save", qos: .utility)

    func save() {
        let lib = library, folder = dataFolder
        Self.saveQueue.async { try? LibraryStore.save(lib, to: folder) }
    }

    /// At quit: writes now, after any save still queued, before the process goes away.
    func saveNow() {
        saveTask?.cancel()
        let lib = library, folder = dataFolder
        Self.saveQueue.sync { try? LibraryStore.save(lib, to: folder) }
    }

    // MARK: Gear

    var primaryBody: GearItem? {
        library.gear.first(where: { $0.isPrimary && $0.kind == .body }) ?? library.gear.first(where: { $0.kind == .body })
    }

    func gear(_ id: UUID?) -> GearItem? { library.gear.first { $0.id == id } }

    func sheet(for g: GearItem?) -> JuzaSheet? { g?.juzaSlug.flatMap { sheets[$0] } }

    func loadSheet(_ slug: String, refresh: Bool = false) {
        guard refresh || sheets[slug] == nil, !loading.contains(slug) else { return }
        loading.insert(slug)
        Task {
            do {
                let s = try await JuzaClient.shared.sheet(slug, refresh: refresh)
                sheets[slug] = s
                sheetErrors[slug] = nil
            } catch {
                sheetErrors[slug] = "Scheda JuzaPhoto non raggiungibile"
            }
            loading.remove(slug)
        }
    }

    func update(_ g: GearItem) {
        guard let i = library.gear.firstIndex(where: { $0.id == g.id }) else { return }
        library.gear[i] = g
    }

    func setPrimary(_ id: UUID) {
        for i in library.gear.indices where library.gear[i].kind == .body {
            library.gear[i].isPrimary = library.gear[i].id == id
        }
    }

    func add(_ p: JuzaProduct) {
        if let existing = library.gear.first(where: { $0.juzaSlug == p.slug }) {
            selectedGear = existing.id
            return
        }
        var g = GearItem(kind: p.kind, name: p.name, brand: p.brand, juzaSlug: p.slug)
        if p.kind == .body && !library.gear.contains(where: { $0.kind == .body }) { g.isPrimary = true }
        library.gear.append(g)
        selectedGear = g.id
        loadSheet(p.slug)
    }

    func addManual(name: String, kind: GearKind) {
        let g = GearItem(kind: kind, name: name)
        library.gear.append(g)
        selectedGear = g.id
    }

    func remove(_ id: UUID) {
        library.gear.removeAll { $0.id == id }
        for i in library.entries.indices { library.entries[i].gear.removeAll { $0 == id } }
        if selectedGear == id { selectedGear = library.gear.first?.id }
    }

    func entries(for gear: UUID) -> [Entry] { library.entries.filter { $0.gear.contains(gear) } }

    // MARK: Catalogue

    func ensureCatalog(refresh: Bool = false) {
        guard catalogProgress == nil else { return }
        if !refresh && !catalog.isEmpty { return }
        catalogProgress = (0, 1)
        catalogError = nil
        Task {
            do {
                let list = try await JuzaClient.shared.loadCatalog(refresh: refresh) { d, t in
                    Task { @MainActor in AppModel.shared.catalogProgress = (d, t) }
                }
                catalog = list
            } catch {
                catalogError = "Catalogo JuzaPhoto non scaricato. Riprova più tardi."
            }
            catalogProgress = nil
        }
    }

    func searchCatalog(_ q: String, kind: GearKind?) -> [JuzaProduct] {
        catalogIndex.rank(q, kind: kind, limit: 60)
    }

    // MARK: Archive

    func entry(_ id: UUID?) -> Entry? { library.entries.first { $0.id == id } }

    func update(_ e: Entry) {
        guard let i = library.entries.firstIndex(where: { $0.id == e.id }) else { return }
        var e = e
        e.updated = Date()
        library.entries[i] = e
    }

    func newEntry(_ kind: EntryKind) {
        var e = Entry(kind: kind, title: "")
        if let g = selectedGear, kind != .export, kind != .note { e.gear = [g] }
        switch kind {
        case .procedure: e.steps = [EntryStep("")]
        case .export, .profile, .settings: e.fields = [EntryField("", "")]
        case .note: break
        }
        library.entries.insert(e, at: 0)
        selectedEntry = e.id
        section = .archive
    }

    func duplicate(_ id: UUID) {
        guard let e = entry(id) else { return }
        var c = e
        c.id = UUID()
        c.title = e.title + " (copia)"
        c.fields = e.fields.map { EntryField($0.label, $0.value) }
        c.steps = e.steps.map { EntryStep($0.text) }
        c.created = Date(); c.updated = Date()
        library.entries.insert(c, at: 0)
        selectedEntry = c.id
    }

    func deleteEntry(_ id: UUID) {
        guard let i = library.entries.firstIndex(where: { $0.id == id }) else { return }
        library.entries.remove(at: i)
        selectedEntry = library.entries.indices.contains(i) ? library.entries[i].id : library.entries.last?.id
    }

    // MARK: Wish list

    func addWish(_ query: String, slug: String?, target: Double?) {
        if let i = library.wishlist.firstIndex(where: { $0.query.lowercased() == query.lowercased() }) {
            if let target { library.wishlist[i].target = target }
            return
        }
        var w = WishItem(query: query, juzaSlug: slug)
        w.target = target
        library.wishlist.append(w)
    }

    func recordPrices(query: String, low: Double?, median: Double?, newPrice: Double?) {
        guard let i = library.wishlist.firstIndex(where: { $0.query.lowercased() == query.lowercased() }) else { return }
        library.wishlist[i].lastLow = low
        library.wishlist[i].lastMedian = median
        if let newPrice { library.wishlist[i].newPrice = newPrice }
        library.wishlist[i].lastChecked = Date()
    }

    func search(_ query: String, slug: String? = nil) {
        section = .market
        MarketModel.shared.run(query, slug: slug)
    }
}

// MARK: Formatting

enum Fmt {
    static func euro(_ v: Double?) -> String {
        guard let v else { return "-" }
        return v.formatted(.currency(code: "EUR").locale(Locale(identifier: "it_IT")).precision(.fractionLength(0)))
    }

    static func kg(_ grams: Double) -> String {
        grams >= 1000 ? String(format: "%.2f kg", grams / 1000).replacingOccurrences(of: ".", with: ",") : "\(Int(grams)) g"
    }

    static func date(_ d: Date) -> String {
        d.formatted(.dateTime.day().month(.abbreviated).year().locale(Locale(identifier: "it_IT")))
    }

    /// One formatter for every row (it is called in the body of each listing).
    private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = Locale(identifier: "it_IT")
        f.unitsStyle = .short
        return f
    }()

    static func relative(_ d: Date) -> String {
        relativeFormatter.localizedString(for: d, relativeTo: Date())
    }
}

func openURL(_ url: URL) {
    guard url.isSafeWebURL else { return }
    // The asynchronous form: the synchronous one waits for Launch Services and the browser,
    // which froze the window for a moment.
    NSWorkspace.shared.open(url, configuration: NSWorkspace.OpenConfiguration(), completionHandler: nil)
}

func copyToPasteboard(_ s: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
}
