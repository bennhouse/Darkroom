import DarkroomCore
import SwiftUI

/// The hub: the main body cut out and lit like a product shot, the lenses on the same table, the
/// focal range they cover, and below the three things used most (pinned archive, wish list,
/// latest changes).
struct HomeView: View {
    @ObservedObject private var model = AppModel.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                hero
                Hairline()
                lenses
                Hairline()
                coverage
                Hairline()
                bottom
            }
        }
        .background(Color.well)
    }

    // MARK: Hero

    private var hero: some View {
        let body = model.primaryBody
        let sheet = model.sheet(for: body)
        return ZStack {
            // Studio light: a wide, faint neutral glow behind the camera.
            RadialGradient(colors: [Color.white.opacity(0.075), Color.white.opacity(0.0)],
                           center: UnitPoint(x: 0.68, y: 0.5), startRadius: 10, endRadius: 520)
            HStack(alignment: .center, spacing: 40) {
                VStack(alignment: .leading, spacing: 0) {
                    GroupLabel(text: "Corpo principale", style: .sidebar)
                    if let body {
                        Text(body.name)
                            .font(.system(size: 44, weight: .semibold))
                            .tracking(-0.8)
                            .foregroundStyle(Color.strong)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                            .padding(.top, 10)
                        Text(subtitle(body, sheet))
                            .font(.system(size: TypeScale.body))
                            .foregroundStyle(Color.soft)
                            .padding(.top, 6)
                        facts(sheet)
                            .padding(.top, 30)
                        HStack(spacing: 8) {
                            Button("Scheda completa") {
                                model.selectedGear = body.id
                                model.section = .gear
                            }
                            .buttonStyle(.secondary)
                            Button("Quanto vale usata") { model.search(body.name, slug: body.juzaSlug) }
                                .buttonStyle(.textual)
                        }
                        .padding(.top, 30)
                    } else {
                        Text("Nessun corpo macchina")
                            .font(.system(size: 30, weight: .semibold))
                            .foregroundStyle(Color.strong)
                            .padding(.top, 10)
                        Button("Aggiungi dal catalogo JuzaPhoto") { model.section = .gear; model.showAddGear = true }
                            .buttonStyle(.primary)
                            .padding(.top, 20)
                    }
                }
                .frame(maxWidth: 440, alignment: .leading)

                ZStack {
                    if let slug = body?.juzaSlug {
                        ProductShot(url: JuzaClient.photoURL(slug, size: .large))
                            .padding(.vertical, 36)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .padding(.horizontal, 56)
        }
        .frame(height: 460)
    }

    private func subtitle(_ g: GearItem, _ s: JuzaSheet?) -> String {
        var parts: [String] = []
        if let m = s?.value("Mount") { parts.append("Attacco \(m)") }
        if let y = s?.year { parts.append("dal \(y)") }
        if let r = s?.rating { parts.append(String(format: "%.1f su JuzaPhoto", r).replacingOccurrences(of: ".", with: ",")) }
        if parts.isEmpty { parts.append(g.brand ?? GearKind.body.singular) }
        return parts.joined(separator: "  ·  ")
    }

    @ViewBuilder
    private func facts(_ s: JuzaSheet?) -> some View {
        if let s {
            let items = heroFacts(s)
            Grid(alignment: .leading, horizontalSpacing: 34, verticalSpacing: 20) {
                ForEach(0..<((items.count + 2) / 3), id: \.self) { row in
                    GridRow {
                        ForEach(items[(row * 3)..<min(items.count, row * 3 + 3)], id: \.1) { v, l in
                            Fact(value: v, label: l, size: 20)
                        }
                    }
                }
            }
        } else {
            HStack(spacing: 8) { Spinner(); Text("Leggo la scheda da JuzaPhoto").font(.system(size: 12)).foregroundStyle(Color.quiet) }
        }
    }

    private func heroFacts(_ s: JuzaSheet) -> [(String, String)] {
        var out: [(String, String)] = []
        if let r = s.value("Risoluzione"), let mp = HTML.first(#"([\d.]+)\s*megapixel"#, in: r)?.first {
            out.append(("\(mp.replacingOccurrences(of: ".", with: ",")) MP", "Risoluzione"))
        }
        if let f = s.value("Formato") { out.append((f.hasPrefix("Fullframe") ? "Full frame" : (f.components(separatedBy: ",").first ?? f), "Sensore")) }
        if let iso = s.value("Sensibilità ISO") { out.append((iso.replacingOccurrences(of: " ISO", with: "").replacingOccurrences(of: " - ", with: "-"), "ISO")) }
        if let b = s.value("Raffica"), let fps = HTML.first(#"([\d.]+)\s*FPS"#, in: b)?.first { out.append(("\(fps) fps", "Raffica")) }
        if let v = s.value("Modalità video") {
            let res = v.components(separatedBy: " ").first ?? v
            let fps = HTML.first(#"@\s*(\d+)"#, in: v)?.first.map { " \($0)p" } ?? ""
            out.append((res + fps, "Video"))
        }
        if let w = s.weightGrams { out.append((Fmt.kg(w), "Peso")) }
        return Array(out.prefix(6))
    }

    // MARK: Lenses

    private var lensItems: [GearItem] {
        let primary = model.primaryBody?.id
        return model.library.gear.filter { $0.id != primary && $0.kind != .accessory }
            .sorted { a, b in
                if a.kind != b.kind { return a.kind == .lens }
                let fa = model.sheet(for: a)?.focalRange?.lowerBound ?? 999, fb = model.sheet(for: b)?.focalRange?.lowerBound ?? 999
                return fa < fb
            }
    }

    private var lenses: some View {
        VStack(alignment: .leading, spacing: 18) {
            // Spacing 2: the text button carries 8 pt of padding of its own.
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                GroupLabel(text: "Corredo")
                // A small text button by the title, not a tile among the lenses. One Text (symbol
                // inline), so its baseline is the word's and sits on the title's baseline.
                Button { model.section = .gear; model.showAddGear = true } label: {
                    Text("\(Image(systemName: "plus"))  Aggiungi")
                        .font(.system(size: TypeScale.small, weight: .medium))
                }
                .buttonStyle(.textual)
                .help("Aggiungi un obiettivo o un corpo (⇧⌘N)")
                Spacer()
                kitTotals
            }
            if lensItems.isEmpty {
                Text("Nessun obiettivo ancora: aggiungi quelli che usi con il corpo principale.")
                    .font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
                    .padding(.vertical, 8)
            } else {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 36) {
                        ForEach(lensItems) { g in LensTile(item: g, sheet: model.sheet(for: g)) }
                    }
                    // Room for a photo that grows under the pointer.
                    .padding(.vertical, 8)
                }
                .scrollIndicators(.never)
                .padding(.vertical, -8)
            }
        }
        .padding(.horizontal, 56)
        .padding(.vertical, 28)
        .background(Color.window)
    }

    private var kitTotals: some View {
        let gear = model.library.gear
        let weight = gear.compactMap { model.sheet(for: $0)?.weightGrams }.reduce(0, +)
        let newValue = gear.compactMap { model.sheet(for: $0)?.price }.reduce(0, +)
        let paid = gear.compactMap(\.pricePaid).reduce(0, +)
        return HStack(spacing: 22) {
            total("\(gear.count)", gear.count == 1 ? "pezzo" : "pezzi")
            if weight > 0 { total(Fmt.kg(weight), "in borsa") }
            if newValue > 0 { total(Fmt.euro(newValue), "a nuovo oggi") }
            if paid > 0 { total(Fmt.euro(paid), "pagati") }
        }
    }

    private func total(_ v: String, _ l: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(v).font(.system(size: TypeScale.body, weight: .semibold)).monospacedDigit().foregroundStyle(Color.strong)
            Text(l).font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
        }
    }

    // MARK: Focal coverage

    private var coverage: some View {
        let lenses = model.library.gear.filter { $0.kind == .lens }.compactMap { g -> (GearItem, ClosedRange<Double>, String?)? in
            guard let s = model.sheet(for: g), let r = s.focalRange else { return nil }
            return (g, r, s.maxAperture)
        }
        return VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .firstTextBaseline) {
                GroupLabel(text: "Copertura focale")
                Spacer()
                Text(gapText(lenses.map(\.1)))
                    .font(.system(size: TypeScale.small))
                    .foregroundStyle(Color.quiet)
            }
            if lenses.isEmpty {
                Text("Aggiungi un obiettivo dal catalogo per vedere le focali coperte.")
                    .font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
            } else {
                FocalRuler(lenses: lenses.map { (short($0.0.name), $0.1, $0.2) })
            }
        }
        .padding(.horizontal, 56)
        .padding(.vertical, 26)
        .background(Color.window)
    }

    private func short(_ name: String) -> String {
        name.replacingOccurrences(of: #"\s+(Di III|VXD|DG DN|FE|AF|G2|Art|Contemporary)\b.*$"#, with: "", options: .regularExpression)
    }

    /// The holes between 16 and 200 mm, in words.
    private func gapText(_ ranges: [ClosedRange<Double>]) -> String {
        guard !ranges.isEmpty else { return "" }
        let sorted = ranges.sorted { $0.lowerBound < $1.lowerBound }
        var gaps: [String] = []
        var reach = sorted[0].upperBound
        for r in sorted.dropFirst() {
            if r.lowerBound > reach + 1 { gaps.append("\(Int(reach + 1))-\(Int(r.lowerBound - 1)) mm") }
            reach = max(reach, r.upperBound)
        }
        let first = sorted[0].lowerBound
        var parts: [String] = []
        if first > 24 { parts.append("sotto \(Int(first)) mm") }
        parts += gaps
        if reach < 135 { parts.append("oltre \(Int(reach)) mm") }
        return parts.isEmpty ? "Da \(Int(first)) a \(Int(reach)) mm senza buchi" : "Scoperto: " + parts.joined(separator: ", ")
    }

    // MARK: Bottom: pinned, wish list, recent

    private var bottom: some View {
        HStack(alignment: .top, spacing: 0) {
            column("In evidenza") {
                let pinned = model.library.entries.filter(\.pinned)
                if pinned.isEmpty {
                    Text("Fissa in evidenza le voci dell'archivio che usi di più.").font(.system(size: 12)).foregroundStyle(Color.quiet).padding(.horizontal, 12)
                }
                ForEach(pinned.prefix(9)) { e in EntryLine(entry: e) }
            }
            Hairline(vertical: true)
            column("Lista desideri") {
                if model.library.wishlist.isEmpty {
                    Text("Dal Mercato, aggiungi ciò che vuoi comprare con il prezzo che pagheresti.").font(.system(size: 12)).foregroundStyle(Color.quiet).padding(.horizontal, 12)
                }
                ForEach(model.library.wishlist) { w in WishLine(item: w) }
            }
            Hairline(vertical: true)
            column("Modificati di recente") {
                ForEach(model.library.entries.sorted { $0.updated > $1.updated }.prefix(7)) { e in
                    EntryLine(entry: e, trailing: Fmt.relative(e.updated))
                }
            }
        }
        .background(Color.page)
    }

    private func column<C: View>(_ title: String, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            GroupLabel(text: title).padding(.horizontal, 12).padding(.bottom, 8)
            content()
        }
        // 44 + the rows' own 12 lands the text on the page's 56 pt margin, like the sections above.
        .padding(.horizontal, 44)
        .padding(.vertical, 26)
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

// MARK: Pieces

struct LensTile: View {
    let item: GearItem
    let sheet: JuzaSheet?
    @State private var hover = false

    var body: some View {
        Button {
            AppModel.shared.selectedGear = item.id
            AppModel.shared.section = .gear
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    if let slug = item.juzaSlug {
                        ProductShot(url: JuzaClient.photoURL(slug, size: .large))
                    } else {
                        Image(systemName: item.kind == .lens ? "camera.aperture" : "camera")
                            .font(.system(size: 34, weight: .ultraLight)).foregroundStyle(Color.quiet)
                    }
                }
                .frame(width: 220, height: 150)
                // Under the pointer the photo comes a little closer, smoothly.
                .scaleEffect(hover && !Motion.reduceMotion ? 1.06 : 1)
                .animation(.timingCurve(0.3, 0, 0.2, 1, duration: 0.35), value: hover)
                Text(item.name)
                    .font(.system(size: TypeScale.body, weight: .medium))
                    .foregroundStyle(hover ? Color.white : Color.strong)
                    .lineLimit(1)
                    .padding(.top, 16)
                Text(line1)
                    .font(.system(size: TypeScale.small))
                    .monospacedDigit()
                    .foregroundStyle(Color.soft)
                    .padding(.top, 3)
                Text(line2)
                    .font(.system(size: TypeScale.small))
                    .monospacedDigit()
                    .foregroundStyle(Color.quiet)
                    .padding(.top, 2)
            }
            .frame(width: 220, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.hover) { hover = h } }
    }

    private var line1: String {
        guard let s = sheet else { return item.kind.singular }
        if let f = s.value("Focale") {
            return [f, s.maxAperture.map { "f/\($0)" }].compactMap { $0 }.joined(separator: "  ·  ")
        }
        return s.keyFacts.prefix(2).map(\.1).joined(separator: "  ·  ")
    }

    private var line2: String {
        guard let s = sheet else { return " " }
        var parts: [String] = []
        if let w = s.weightGrams { parts.append(Fmt.kg(w)) }
        if let d = s.value("Diametro filtri") { parts.append("filtri \(d) mm") }
        if let p = s.price { parts.append("nuovo \(Fmt.euro(p))") }
        return parts.joined(separator: "  ·  ")
    }
}

/// Focal lengths on a log scale (as the eye sees them), one line per lens.
struct FocalRuler: View {
    let lenses: [(String, ClosedRange<Double>, String?)]
    private let lo = 10.0, hi = 300.0
    private let marks: [Double] = [12, 16, 20, 24, 28, 35, 50, 70, 85, 105, 135, 200, 300]

    var body: some View {
        GeometryReader { g in
            let w = g.size.width - 150
            let x: (Double) -> CGFloat = { f in CGFloat(log(f / lo) / log(hi / lo)) * w }
            ZStack(alignment: .topLeading) {
                // Scale.
                ForEach(marks, id: \.self) { m in
                    Rectangle().fill(Color.white.opacity(0.06)).frame(width: 1, height: CGFloat(lenses.count) * 26 + 6)
                        .offset(x: x(m), y: 0)
                    Text("\(Int(m))")
                        .font(.system(size: TypeScale.micro))
                        .monospacedDigit()
                        .foregroundStyle(Color.quiet)
                        .fixedSize()
                        .offset(x: x(m) - 6, y: CGFloat(lenses.count) * 26 + 12)
                }
                ForEach(Array(lenses.enumerated()), id: \.offset) { i, l in
                    let a = x(l.1.lowerBound), b = x(l.1.upperBound)
                    let y = CGFloat(i) * 26 + 6
                    Capsule()
                        .fill(Color.white.opacity(0.65))
                        .frame(width: max(8, b - a), height: 8)
                        .offset(x: l.1.lowerBound == l.1.upperBound ? a - 4 : a, y: y + 4)
                    HStack(spacing: 6) {
                        Text(l.0).font(.system(size: TypeScale.small, weight: .medium)).foregroundStyle(Color.strong)
                        if let ap = l.2 { Text("f/\(ap)").font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet) }
                    }
                    .fixedSize()
                    .offset(x: max(a, b) + 12, y: y)
                }
            }
        }
        .frame(height: CGFloat(lenses.count) * 26 + 30)
    }
}

struct EntryLine: View {
    let entry: Entry
    var trailing: String?

    var body: some View {
        HoverRow(action: {
            AppModel.shared.selectedEntry = entry.id
            AppModel.shared.section = .archive
        }) {
            HStack(spacing: 10) {
                Image(systemName: entry.kind.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.soft)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.title.isEmpty ? "Senza titolo" : entry.title)
                        .font(.system(size: TypeScale.body))
                        .foregroundStyle(Color.strong)
                        .lineLimit(1)
                    if !entry.summary.isEmpty {
                        Text(entry.summary).font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet).lineLimit(1)
                    }
                }
                Spacer(minLength: 8)
                if let trailing {
                    Text(trailing).font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

struct WishLine: View {
    let item: WishItem

    var body: some View {
        HoverRow(action: { AppModel.shared.search(item.query, slug: item.juzaSlug) }) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.query).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong).lineLimit(1)
                    Text(detail).font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet).lineLimit(1)
                }
                Spacer(minLength: 8)
                if let t = item.target {
                    HStack(spacing: 6) {
                        if let low = item.lastLow, low <= t {
                            Circle().fill(Color.positive).frame(width: 6, height: 6).help("C'è un annuncio sotto il tuo prezzo")
                        }
                        Text(Fmt.euro(t)).font(.system(size: TypeScale.body, weight: .medium)).monospacedDigit().foregroundStyle(Color.soft)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
        }
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .contextMenu {
            Button("Togli dalla lista") { AppModel.shared.library.wishlist.removeAll { $0.id == item.id } }
        }
        .help("Clic per cercarlo nel mercato")
    }

    private var detail: String {
        guard item.lastChecked != nil else { return "Mai cercato: clic per cercare" }
        var parts: [String] = []
        if let l = item.lastLow { parts.append("da \(Fmt.euro(l))") }
        if let m = item.lastMedian { parts.append("mediana \(Fmt.euro(m))") }
        if let n = item.newPrice { parts.append("nuovo \(Fmt.euro(n))") }
        return parts.joined(separator: "  ·  ")
    }
}
