import AppKit
import DarkroomCore
import Foundation
import ScovaCore

// darkroom-cli selftest <fixtures folder>   parsers over saved pages
// darkroom-cli juza-sheet <slug>            live spec sheet
// darkroom-cli juza-catalog [--refresh]     builds or reads the catalogue cache
// darkroom-cli juza-search <words>          ranks the cached catalogue
// darkroom-cli rce <query>                  live RCE Foto search
// darkroom-cli mpb <query>                  live MPB search (hidden WebKit view)
// darkroom-cli cutout <in> <out.png>         white-background cutout of a product photo

let args = Array(CommandLine.arguments.dropFirst())
var failures = 0
func check(_ ok: Bool, _ what: String) {
    print((ok ? "ok    " : "FAIL  ") + what)
    if !ok { failures += 1 }
}

func selftest(_ dir: String) {
    func read(_ name: String) -> String { (try? String(contentsOfFile: dir + "/" + name, encoding: .utf8)) ?? "" }

    let cam = JuzaParser.sheet(read("juza-camera.html"), slug: "sony_a7iv")
    check(cam.name == "Sony A7 IV", "juza camera name: \(cam.name)")
    check(cam.sections.count >= 4, "juza camera sections: \(cam.sections.map(\.title))")
    check(cam.value("Mount") == "Sony E", "juza mount: \(cam.value("Mount") ?? "nil")")
    check(cam.weightGrams == 658, "juza weight: \(cam.weightGrams ?? -1)")
    check(cam.rating == 9.3 && (cam.ratingCount ?? 0) > 50, "juza rating: \(cam.rating ?? -1) / \(cam.ratingCount ?? -1)")
    check(cam.price == 1989, "juza price: \(cam.price ?? -1)")
    check(cam.reviews.count >= 3, "juza reviews: \(cam.reviews.count) first: \(cam.reviews.first?.author ?? "-") \(cam.reviews.first?.date ?? "-")")
    check(cam.photos.first?.lastPathComponent == "sony_a7iv_1200px.jpg", "juza photos: \(cam.photos.map(\.lastPathComponent))")
    check(!cam.used.isEmpty, "juza used: \(cam.used.map { "\($0.seller) \($0.price)" })")
    check(cam.intro?.isEmpty == false, "juza intro: \(cam.intro?.prefix(90) ?? "nil")")
    print("      key facts: \(cam.keyFacts.map { "\($0.0)=\($0.1)" })")

    let lens = JuzaParser.sheet(read("juza-lens.html"), slug: "tamron_28-75iii_f2-8g2")
    check(lens.isLens, "juza lens kind")
    check(lens.focalRange == 28...75, "juza focal: \(String(describing: lens.focalRange))")
    check(lens.maxAperture == "2.8", "juza aperture: \(lens.maxAperture ?? "nil")")
    check(lens.price == 684, "juza lens price: \(lens.price ?? -1)")
    check(lens.rating == 9.6, "juza lens rating: \(lens.rating ?? -1)")
    print("      key facts: \(lens.keyFacts.map { "\($0.0)=\($0.1)" })")

    let brand = JuzaParser.brandProducts(read("juza-brand.html"), kind: .body, brand: "Sony")
    check(brand.count > 150, "juza brand products: \(brand.count)")
    if let a = brand.first(where: { $0.slug == "sony_a7iv" }) {
        check(a.name == "Sony A7 IV", "juza brand item name: \(a.name)")
        check(a.summary?.contains("MP") == true, "juza brand summary: \(a.summary ?? "nil") price \(a.price ?? -1) rating \(a.rating ?? -1) group \(a.group ?? "nil")")
    } else { check(false, "juza brand has sony_a7iv") }
    let ranked = JuzaClient.rank(brand, query: "a7 iv")
    check(ranked.first?.slug == "sony_a7iv", "juza rank 'a7 iv': \(ranked.prefix(3).map(\.slug))")
    let ranked2 = JuzaClient.rank(brand, query: "sony a7iii")
    check(ranked2.first?.slug == "sony_a7iii", "juza rank 'sony a7iii': \(ranked2.prefix(3).map(\.slug))")

    let rce = ShopParser.rce(read("rce-search.html"))
    check(rce.count > 10, "rce offers: \(rce.count)")
    let rceA7 = ShopParser.relevant(rce, plan: QueryPlan("sony a7 iii"))
    check(rceA7.first?.name == "Sony A7 III", "rce relevant: \(rceA7.map { "\($0.name) \($0.count ?? -1) \($0.minPrice ?? -1)-\($0.maxPrice ?? -1)" })")

    let mpbHTML = read("mpb-search.html")
    if let r = mpbHTML.range(of: #"<script id="__NEXT_DATA__"[^>]*>"#, options: .regularExpression),
       let end = mpbHTML.range(of: "</script>", range: r.upperBound..<mpbHTML.endIndex) {
        let mpb = ShopParser.mpb(nextData: String(mpbHTML[r.upperBound..<end.lowerBound]))
        check(mpb.count >= 3, "mpb offers: \(mpb.count)")
        let g2 = ShopParser.relevant(mpb, plan: QueryPlan("tamron 28-75 g2"))
        check(g2.contains { $0.name.contains("G2 - Attacco Sony FE") }, "mpb relevant: \(g2.map { "\($0.name) \($0.count ?? -1) \($0.minPrice ?? -1)" })")
    } else { check(false, "mpb fixture has __NEXT_DATA__") }

    let lib = Seeds.library()
    check(lib.gear.count == 3 && lib.entries.isEmpty, "seeds: \(lib.gear.count) gear, empty archive")
    print(failures == 0 ? "\nall passed" : "\n\(failures) failed")
}

@MainActor
func runMain() async {
    switch args.first {
    case "rank-bench":
        // Times the catalogue ranking the market's completion runs on every keystroke.
        let cat = await JuzaClient.shared.cachedCatalog()
        let t0 = Date()
        let index = CatalogIndex(cat)
        print(String(format: "index built in %.1f ms", Date().timeIntervalSince(t0) * 1000))
        for q in ["s", "si", "sig", "sigm", "sigma 2", "sigma 24-70", "nikon z 50"] {
            let t = Date()
            let r = index.rank(q, limit: 60)
            print(String(format: "%-14@ %5.1f ms  %d", q as NSString, Date().timeIntervalSince(t) * 1000, r.count))
        }
        print("catalogue:", cat.count)
    case "juza-mount":
        let set = (try? await JuzaClient.shared.lenses(brand: args[1], mount: args[2])) ?? []
        print(set.count, set.sorted().prefix(40).joined(separator: " "))
    case "plan":
        let p = QueryPlan(args.dropFirst().joined(separator: " "))
        print("code:", p.modelCode ?? "-", "words:", p.words, "variants:", p.variants.map(\.text))
    case "match":
        // match <query> -- <title>
        let parts = args.dropFirst().joined(separator: " ").components(separatedBy: " -- ")
        print(QueryPlan(parts[0]).match(title: parts[1], description: nil).map { "\($0)" } ?? "no")
    case "cutout":
        guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: args[1]) as CFURL, nil),
              let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { print("unreadable"); exit(1) }
        let t = Date()
        guard let cut = Cutout.whiteBackground(img) else { print("not a white background"); exit(1) }
        let rep = NSBitmapImageRep(cgImage: cut)
        try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[2]))
        print("\(cut.width)x\(cut.height) in \(Int(Date().timeIntervalSince(t) * 1000)) ms")
    case "selftest":
        selftest(args.count > 1 ? args[1] : "Tests/Fixtures")
    case "juza-sheet":
        do {
            let s = try await JuzaClient.shared.sheet(args[1], refresh: true)
            print(s.name, s.price ?? -1, s.rating ?? -1)
            for sec in s.sections { print("[\(sec.title)]"); for r in sec.rows { print("  \(r.label): \(r.value)\(r.note.map { "  (\($0))" } ?? "")") } }
            print("reviews:", s.reviews.count, "used:", s.used.count, "photos:", s.photos.count, "mounts:", s.mounts ?? [])
        } catch { print("error:", error); failures += 1 }
    case "juza-catalog":
        do {
            let list = try await JuzaClient.shared.loadCatalog(refresh: args.contains("--refresh")) { d, t in
                FileHandle.standardError.write("\r\(d)/\(t)".data(using: .utf8)!)
            }
            print("\n\(list.count) products, \(list.filter { $0.kind == .body }.count) bodies, \(list.filter { $0.kind == .lens }.count) lenses")
        } catch { print("error:", error); failures += 1 }
    case "juza-search":
        let q = args.dropFirst().joined(separator: " ")
        for p in await JuzaClient.shared.search(q, limit: 10) { print(p.slug, "|", p.name, "|", p.price ?? -1, "|", p.group ?? "") }
    case "rce":
        let q = args.dropFirst().joined(separator: " ")
        do {
            let all = try await Shops.rce(q)
            for o in ShopParser.relevant(all, plan: QueryPlan(q)) { print(o.name, o.count ?? -1, o.minPrice ?? -1, o.maxPrice ?? -1, o.url) }
            print("(\(all.count) models in total)")
        } catch { print("error:", error); failures += 1 }
    case "mpb":
        let q = args.dropFirst().joined(separator: " ")
        do {
            let all = try await Shops.mpb(q, browser: VintedBrowser())
            for o in ShopParser.relevant(all, plan: QueryPlan(q)) { print(o.name, o.count ?? -1, o.minPrice ?? -1, o.maxPrice ?? -1, o.url) }
            print("(\(all.count) models in total)")
        } catch { print("error:", error); failures += 1 }
    default:
        print("usage: darkroom-cli selftest|juza-sheet|juza-catalog|juza-search|rce|mpb ...")
    }
    exit(failures == 0 ? 0 : 1)
}

// WebKit needs a running main loop.
_ = NSApplication.shared
Task { @MainActor in await runMain() }
RunLoop.main.run()
