import Foundation
import ScovaCore

/// eBay's official Browse API (application token, no user login). The keys are the user's own
/// (developer account "Application Keys": App ID and Cert ID), typed in Settings and kept in the
/// Keychain; Darkroom never ships or writes keys.
public actor EbayAuth {
    public struct Keys: Sendable, Equatable {
        public var clientID: String
        public var clientSecret: String
        public init(clientID: String, clientSecret: String) {
            self.clientID = clientID
            self.clientSecret = clientSecret
        }
    }

    private let keys: Keys
    private var token: String?
    private var expires = Date.distantPast

    public init(keys: Keys) { self.keys = keys }

    public func bearer() async throws -> String {
        if let token, expires.timeIntervalSinceNow > 60 { return token }
        var req = URLRequest(url: URL(string: "https://api.ebay.com/identity/v1/oauth2/token")!)
        req.httpMethod = "POST"
        let basic = Data("\(keys.clientID):\(keys.clientSecret)".utf8).base64EncodedString()
        req.setValue("Basic \(basic)", forHTTPHeaderField: "Authorization")
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = Data("grant_type=client_credentials&scope=https%3A%2F%2Fapi.ebay.com%2Foauth%2Fapi_scope".utf8)
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            throw SiteError.notConfigured(.ebay, status == 401 ? "chiavi API non valide" : "token non ottenuto (HTTP \(status))")
        }
        struct T: Decodable { let access_token: String; let expires_in: Double }
        let t = try JSONDecoder().decode(T.self, from: data)
        token = t.access_token
        expires = Date().addingTimeInterval(t.expires_in)
        return t.access_token
    }
}

public struct EbaySource: MarketplaceSource {
    public let site = Site.ebay
    public let pageSize = 100
    let auth: EbayAuth

    /// Item locations accepted: the EU only (eBay's region filter is sometimes ignored).
    public static let euCountries: Set<String> = [
        "AT", "BE", "BG", "HR", "CY", "CZ", "DK", "EE", "FI", "FR", "DE", "GR", "HU", "IE", "IT", "LV",
        "LT", "LU", "MT", "NL", "PL", "PT", "RO", "SK", "SI", "ES", "SE",
    ]

    public init(auth: EbayAuth) { self.auth = auth }

    public func search(_ variant: QueryVariant, page: Int) async throws -> SearchPage {
        var c = URLComponents(string: "https://api.ebay.com/buy/browse/v1/item_summary/search")!
        c.queryItems = [
            .init(name: "q", value: variant.text),
            .init(name: "limit", value: String(pageSize)),
            .init(name: "offset", value: String(page * pageSize)),
            .init(name: "filter", value: "itemLocationRegion:EUROPEAN_UNION,deliveryCountry:IT"),
        ]
        var req = URLRequest(url: c.url!, timeoutInterval: 25)
        req.setValue("Bearer \(try await auth.bearer())", forHTTPHeaderField: "Authorization")
        req.setValue("EBAY_IT", forHTTPHeaderField: "X-EBAY-C-MARKETPLACE-ID")
        req.setValue("it-IT", forHTTPHeaderField: "Accept-Language")
        let (data, response) = try await URLSession.shared.data(for: req)
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard status == 200 else {
            if status == 429 { throw SiteError.blocked(.ebay, status: status) }
            throw SiteError.badResponse(.ebay, "HTTP \(status)")
        }
        let r: Response
        do { r = try JSONDecoder().decode(Response.self, from: data) } catch { throw SiteError.badResponse(.ebay, "\(error)") }
        let items = r.itemSummaries ?? []
        let listings = items.compactMap(Self.listing)
        return SearchPage(listings: listings, totalCount: r.total,
                          hasMore: items.count == pageSize && (page + 1) * pageSize < (r.total ?? 0))
    }

    static func listing(_ i: Item) -> Listing? {
        guard let url = URL(string: i.itemWebUrl), url.isSafeWebURL else { return nil }
        let country = i.itemLocation?.country
        if let country, !euCountries.contains(country) { return nil }
        let price = i.price.flatMap { p in Double(p.value).map { Money(amount: $0, currency: p.currency) } }
        var images = [i.image?.imageUrl].compactMap { $0 } + (i.additionalImages ?? []).map(\.imageUrl)
        images = images.filter { !$0.isEmpty }
        var place = i.itemLocation?.city
        if place == nil || place?.isEmpty == true { place = country }
        else if let country, country != "IT" { place = "\(place!) (\(country))" }
        return Listing(id: "ebay:\(i.itemId)", site: .ebay, title: i.title, description: i.shortDescription,
                       price: price, url: url, imageURLs: images.compactMap(URL.init(string:)).filter(\.isSafeWebURL),
                       condition: i.condition, location: place, countryCode: country,
                       shippable: true, isBusiness: nil,
                       postedAt: i.itemCreationDate.flatMap { ISO8601DateFormatter().date(from: $0) })
    }

    struct Response: Decodable {
        let total: Int?
        let itemSummaries: [Item]?
    }

    struct Item: Decodable {
        let itemId: String
        let title: String
        let itemWebUrl: String
        let price: Price?
        let image: Image?
        let additionalImages: [Image]?
        let condition: String?
        let shortDescription: String?
        let itemLocation: Location?
        let itemCreationDate: String?
        struct Price: Decodable { let value: String; let currency: String }
        struct Image: Decodable { let imageUrl: String }
        struct Location: Decodable { let country: String?; let city: String? }
    }
}
