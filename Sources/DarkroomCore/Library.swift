import Foundation

/// What the user keeps in Darkroom: their gear, the archive (procedures, export presets, picture
/// profile recipes, camera settings, notes) and the wish list. One JSON file in Application Support.
public struct GearItem: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var kind: GearKind
    public var name: String
    public var brand: String?
    public var juzaSlug: String?
    /// Shown large on the home page (one body).
    public var isPrimary: Bool = false
    public var serial: String = ""
    public var purchased: Date?
    public var pricePaid: Double?
    public var shutterCount: Int?
    public var firmware: String = ""
    public var notes: String = ""
    public var added = Date()

    public init(id: UUID = UUID(), kind: GearKind, name: String, brand: String? = nil, juzaSlug: String? = nil, isPrimary: Bool = false) {
        self.id = id
        self.kind = kind
        self.name = name
        self.brand = brand
        self.juzaSlug = juzaSlug
        self.isPrimary = isPrimary
    }
}

public enum EntryKind: String, Codable, CaseIterable, Sendable {
    case procedure, export, profile, settings, note

    public var title: String {
        switch self {
        case .procedure: "Procedure"
        case .export: "Esportazione"
        case .profile: "Picture profile"
        case .settings: "Impostazioni"
        case .note: "Note"
        }
    }

    public var singular: String {
        switch self {
        case .procedure: "Procedura"
        case .export: "Preset di esportazione"
        case .profile: "Ricetta picture profile"
        case .settings: "Impostazioni"
        case .note: "Nota"
        }
    }

    public var symbol: String {
        switch self {
        case .procedure: "checklist"
        case .export: "square.and.arrow.up"
        case .profile: "camera.filters"
        case .settings: "slider.horizontal.3"
        case .note: "text.alignleft"
        }
    }
}

public struct EntryField: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var label: String
    public var value: String
    public init(_ label: String, _ value: String) { self.label = label; self.value = value }
}

public struct EntryStep: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var text: String
    public var done = false
    public init(_ text: String) { self.text = text }
}

public struct Entry: Codable, Hashable, Identifiable, Sendable {
    public var id: UUID
    public var kind: EntryKind
    public var title: String
    /// One line under the title.
    public var summary: String = ""
    public var tags: [String] = []
    /// Gear this entry is about.
    public var gear: [UUID] = []
    public var fields: [EntryField] = []
    public var steps: [EntryStep] = []
    public var body: String = ""
    public var pinned = false
    public var created = Date()
    public var updated = Date()

    public init(id: UUID = UUID(), kind: EntryKind, title: String) {
        self.id = id
        self.kind = kind
        self.title = title
    }

    /// Plain text of the whole entry, for search and "copy all".
    public var plainText: String {
        var parts = [title, summary]
        parts += fields.map { "\($0.label): \($0.value)" }
        parts += steps.enumerated().map { "\($0.offset + 1). \($0.element.text)" }
        if !body.isEmpty { parts.append(body) }
        if !tags.isEmpty { parts.append(tags.map { "#" + $0 }.joined(separator: " ")) }
        return parts.filter { !$0.isEmpty }.joined(separator: "\n")
    }
}

public struct WishItem: Codable, Hashable, Identifiable, Sendable {
    public var id = UUID()
    public var query: String
    public var juzaSlug: String?
    /// Price the user would pay.
    public var target: Double?
    /// From the last search: cheapest clean match, median of the clean matches, new price.
    public var lastLow: Double?
    public var lastMedian: Double?
    public var newPrice: Double?
    public var lastChecked: Date?
    public var added = Date()

    public init(query: String, juzaSlug: String? = nil) {
        self.query = query
        self.juzaSlug = juzaSlug
    }
}

public struct Library: Codable, Sendable {
    public var version = 1
    public var gear: [GearItem] = []
    public var entries: [Entry] = []
    public var wishlist: [WishItem] = []
    public init() {}
}

public enum LibraryStore {
    public static var folder: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Darkroom", isDirectory: true)
    }

    public static func load(from folder: URL = folder) -> Library? {
        read(folder.appendingPathComponent("library.json"))
    }

    private static func read(_ url: URL) -> Library? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let d = JSONDecoder()
        d.dateDecodingStrategy = .iso8601
        return try? d.decode(Library.self, from: data)
    }

    /// What to open at launch. A library.json that exists but cannot be read is never written
    /// over: it is moved aside as library.unreadable-<date>.json, and the previous save is used
    /// instead when there is one. `nil`: nothing usable, start from the examples.
    public static func open(from folder: URL = folder) -> Library? {
        if let lib = load(from: folder) { return lib }
        let url = folder.appendingPathComponent("library.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return nil }
        let stamp = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of: ":", with: "-")
        let aside = folder.appendingPathComponent("library.unreadable-\(stamp).json")
        try? FileManager.default.moveItem(at: url, to: aside)
        let previous = folder.appendingPathComponent("library.previous.json")
        guard let lib = read(previous) else { return nil }
        try? FileManager.default.copyItem(at: previous, to: url)
        return lib
    }

    public static func save(_ lib: Library, to folder: URL = folder) throws {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let e = JSONEncoder()
        e.dateEncodingStrategy = .iso8601
        e.outputFormatting = [.prettyPrinted, .sortedKeys]
        let url = folder.appendingPathComponent("library.json")
        // Keep the previous file once, in case a save goes wrong.
        if FileManager.default.fileExists(atPath: url.path) {
            let bak = folder.appendingPathComponent("library.previous.json")
            try? FileManager.default.removeItem(at: bak)
            try? FileManager.default.copyItem(at: url, to: bak)
        }
        try e.encode(lib).write(to: url, options: .atomic)
    }
}
