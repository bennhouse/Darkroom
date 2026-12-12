import Foundation

/// First-launch content: an example kit, so the app is not empty on first open. The archive starts
/// empty: it holds the user's own notes, nobody else's.
public enum Seeds {
    public static let body = UUID(uuidString: "6B7A1C2E-0000-4000-8000-0000000000B6")!
    public static let zoom = UUID(uuidString: "6B7A1C2E-0000-4000-8000-000000024120")!
    public static let prime = UUID(uuidString: "6B7A1C2E-0000-4000-8000-000000000050")!

    public static func library() -> Library {
        var lib = Library()
        lib.gear = [
            GearItem(id: body, kind: .body, name: "Nikon Z6 III", brand: "Nikon", juzaSlug: "nikon_z6iii", isPrimary: true),
            GearItem(id: zoom, kind: .lens, name: "Nikon Z 24-120mm f/4 S", brand: "Nikon", juzaSlug: "nikon_z24-120_f4"),
            GearItem(id: prime, kind: .lens, name: "Nikon Z 50mm f/1.8 S", brand: "Nikon", juzaSlug: "nikon_z50_f1-8s"),
        ]
        lib.gear[1].notes = "Il tuttofare: ghiera di controllo personalizzabile e pulsante L-Fn sul barilotto."
        lib.wishlist = [WishItem(query: "Nikon Z 85mm f/1.8 S", juzaSlug: "nikon_z85_f1-8")]
        lib.wishlist[0].target = 600
        return lib
    }
}
