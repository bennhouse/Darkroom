import DarkroomCore
import ScovaCore
import SwiftUI
import WebKit

/// Search and buy: the JuzaPhoto sheet of the product, where the price stands (new, shops,
/// private sellers), then the offers. Side column on `window`, results on `page`.
struct MarketView: View {
    @ObservedObject private var market = MarketModel.shared
    @ObservedObject private var model = AppModel.shared

    var body: some View {
        VStack(spacing: 0) {
            SearchHeader()
                .zIndex(2)
            Hairline()
            if market.active == nil {
                MarketLanding()
            } else if market.pick != nil {
                MarketPicker()
            } else {
                HStack(spacing: 0) {
                    MarketSide()
                        .frame(width: 320)
                        .background(Color.window)
                    Hairline(vertical: true)
                    MarketResults()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color.page)
                }
            }
        }
        .background(Color.page)
        .sheet(isPresented: Binding(get: { market.verification != nil }, set: { if !$0 { market.verification = nil } })) {
            if let site = market.verification { VerificationSheet(site: site) }
        }
    }
}

// MARK: Search header

struct SearchHeader: View {
    @ObservedObject private var market = MarketModel.shared
    @ObservedObject private var model = AppModel.shared
    @State private var focused = false
    @State private var suggestionsOn = false
    /// Row picked with ↑ ↓ in the list under the field.
    @State private var highlight: Int?
    /// The product accepted from the completion (Tab or →), while the text still names it.
    @State private var accepted: JuzaProduct?
    @State private var fieldWidth: CGFloat = 820

    private var typed: String { market.query.trimmingCharacters(in: .whitespaces) }

    /// Catalogue products for the text, lenses for other mounts left out (when that is known).
    /// Kept in state and worked out once per change: the body reads it several times per frame.
    @State private var suggestions: [JuzaProduct] = []

    private func refreshSuggestions() {
        guard typed.count >= 2, typed != market.active else { if !suggestions.isEmpty { suggestions = [] }; return }
        let found = model.searchCatalog(typed, kind: nil)
        var fitting = market.pickMountOnly ? found.filter { market.fitsBody($0) != false } : found
        if fitting.isEmpty { fitting = found }
        let next = Array(fitting.prefix(7))
        if next != suggestions { suggestions = next }
    }

    /// The first suggestion whose name starts with what is typed: shown in grey, taken with Tab or →.
    private var completion: JuzaProduct? {
        guard accepted == nil, !market.query.isEmpty, !market.query.hasSuffix(" ") || typed.count >= 2 else { return nil }
        let lower = market.query.lowercased()
        return suggestions.first { $0.name.lowercased().hasPrefix(lower) && $0.name.count > market.query.count }
    }

    var body: some View {
        HStack(spacing: 14) {
            // Always in the layout, so the field never moves: it only fades in when there is
            // somewhere to go back from.
            IconButton(symbol: "chevron.left", size: 30, symbolSize: 13, label: "Torna all'inizio del Mercato (⌘[)") {
                market.close()
            }
            .opacity(market.active != nil ? 1 : 0)
            .allowsHitTesting(market.active != nil)
            .accessibilityHidden(market.active == nil)
            .animation(Motion.reduceMotion ? nil : .easeOut(duration: 0.22), value: market.active != nil)
            HStack(spacing: 10) {
                // One fixed slot for the glass and the spinner: the text after it does not shift.
                ZStack {
                    if market.running { Spinner(size: 14) } else {
                        Image(systemName: "magnifyingglass").font(.system(size: 15, weight: .medium)).foregroundStyle(Color.quiet)
                    }
                }
                .frame(width: 18, height: 18)
                CompletingField(
                    text: $market.query, focused: $focused,
                    placeholder: "Cerca un corpo o un obiettivo: Sony FE 85 1.8, Sigma 24-70 DG DN, Tamron…",
                    completion: completion.map { String($0.name.dropFirst(market.query.count)) },
                    onAccept: accept, onSubmit: submit, onMove: move,
                    onCancel: { if suggestionsOn { suggestionsOn = false } else { focused = false } })
                    .overlay(alignment: .leading) { ghost }
                if market.running {
                    Button("Ferma") { market.cancel() }.buttonStyle(.textual)
                } else if !market.query.isEmpty {
                    IconButton(symbol: "xmark.circle.fill", size: 22, symbolSize: 12, label: "Svuota") { market.query = ""; focused = true }
                }
            }
            .padding(.horizontal, 14)
            .frame(height: 42)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.well))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(focused ? Color.lineStrong : Color.line, lineWidth: 1))
            .frame(maxWidth: 820)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { fieldWidth = $0 }
            .overlay(alignment: .topLeading) {
                if suggestionsOn, !suggestions.isEmpty {
                    suggestionList.offset(y: 48)
                }
            }
            Spacer(minLength: 0)
            sourceToggles
        }
        .padding(.horizontal, 24)
        .frame(height: 68)
        .background(Color.window)
        .onAppear { model.ensureCatalog(); if market.active == nil { focused = true } }
        .onChange(of: market.focusSearch) { _, on in
            if on { focused = true; market.focusSearch = false }
        }
        .onChange(of: market.query) { _, q in
            refreshSuggestions()
            suggestionsOn = focused
            highlight = nil
            if let a = accepted, q != a.name { accepted = nil }
            market.prefetchMounts(for: suggestions)
        }
        .onChange(of: market.mountLenses) { _, _ in refreshSuggestions() }
        .onChange(of: market.active) { _, _ in refreshSuggestions() }
        .onChange(of: market.pickMountOnly) { _, _ in refreshSuggestions() }
        .onChange(of: model.catalog.count) { _, _ in refreshSuggestions() }
        .onChange(of: focused) { _, f in if !f { Task { try? await Task.sleep(for: .milliseconds(150)); suggestionsOn = false } } }
    }

    /// The completion drawn after the typed text, in the field's own font.
    @ViewBuilder private var ghost: some View {
        if focused, let c = completion {
            HStack(spacing: 0) {
                Text(market.query).hidden()
                Text(c.name.dropFirst(market.query.count)).foregroundStyle(Color.quiet)
                Text("  ⇥").font(.system(size: 11, weight: .medium)).foregroundStyle(Color.quiet.opacity(0.7))
            }
            .font(.system(size: 18))
            .lineLimit(1)
            .padding(.leading, 2)
            .allowsHitTesting(false)
        }
    }

    private func accept() {
        guard let c = completion else { return }
        accepted = c
        market.query = c.name
        suggestionsOn = false
    }

    private func move(_ d: Int) {
        guard !suggestions.isEmpty else { return }
        suggestionsOn = true
        let n = suggestions.count
        highlight = highlight.map { max(0, min(n - 1, $0 + d)) } ?? (d > 0 ? 0 : n - 1)
    }

    /// Enter: the highlighted row, else the accepted completion, else the text (a picker when
    /// it names more than one product).
    private func submit() {
        let pickRow = highlight.flatMap { $0 < suggestions.count ? suggestions[$0] : nil }
        suggestionsOn = false
        // The field stays focused (and highlighted) after Return, ready for the next search.
        highlight = nil
        if let p = pickRow ?? accepted {
            accepted = nil
            market.run(p.marketQuery, slug: p.slug)
        } else {
            market.run(market.query)
        }
    }

    private var suggestionList: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Catalogo JuzaPhoto")
                Spacer()
                if let m = market.bodyMount, market.pickMountOnly, JuzaClient.mountKey(m) != nil {
                    Text("obiettivi con attacco \(m)")
                }
            }
            .font(.system(size: TypeScale.small, weight: .semibold)).foregroundStyle(Color.quiet)
            .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 4)
            ForEach(Array(suggestions.enumerated()), id: \.element.id) { i, p in
                HoverRow(action: { suggestionsOn = false; focused = false; market.run(p.marketQuery, slug: p.slug) }) {
                    HStack(spacing: 10) {
                        RemoteImage(url: p.thumbURL, cutout: true, maxPixels: 240).frame(width: 34, height: 26)
                        Text(p.name).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong).lineLimit(1)
                        Spacer(minLength: 6)
                        if let price = p.price {
                            Text(Fmt.euro(price)).font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet)
                        }
                        Text(p.kind.singular).font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
                    }
                    .padding(.horizontal, 12).frame(height: 34)
                    .background(highlight == i ? Color.white.opacity(0.06) : .clear)
                }
            }
            Text("Invio: tutti i risultati per «\(typed)»")
                .font(.system(size: TypeScale.micro)).foregroundStyle(Color.quiet)
                .padding(.horizontal, 12).padding(.top, 6)
        }
        .padding(.bottom, 8)
        .frame(width: fieldWidth)
        .floatingPanel()
    }

    private var sourceToggles: some View {
        HStack(spacing: 4) {
            Button { market.hideShops.toggle() } label: { Chip(text: "Negozi", active: !market.hideShops) }
                .buttonStyle(.plain)
                .opacity(market.hideShops ? 0.55 : 1)
                .help(market.hideShops ? "Mostra MPB, RCE Foto e i venditori professionali" : "Nascondi MPB, RCE Foto e i venditori professionali")
            ForEach(MarketModel.siteChips, id: \.self) { s in
                let off = market.hidden.contains(s)
                Button {
                    if off { market.hidden.remove(s) } else { market.hidden.insert(s) }
                } label: { Chip(text: s.displayName, active: !off) }
                    .buttonStyle(.plain)
                    .opacity(off ? 0.55 : 1)
                    .help(off ? "Mostra \(s.displayName)" : "Nascondi \(s.displayName)")
            }
        }
    }
}

// MARK: Picker (a search that names more than one product)

struct MarketPicker: View {
    @ObservedObject private var market = MarketModel.shared

    private var groups: [(String, [JuzaProduct])] {
        let list = market.pickVisible
        let current = list.filter { !$0.discontinued }, old = list.filter(\.discontinued)
        var out: [(String, [JuzaProduct])] = []
        for (title, kind) in [("Fotocamere", GearKind.body), ("Obiettivi", GearKind.lens)] {
            let a = current.filter { $0.kind == kind }
            if !a.isEmpty { out.append((title, a)) }
        }
        let rest = current.filter { $0.kind != .body && $0.kind != .lens }
        if !rest.isEmpty { out.append(("Altro", rest)) }
        if !old.isEmpty { out.append(("Fuori produzione", old)) }
        return out
    }

    private var hasLenses: Bool { market.pick?.contains { $0.kind == .lens } ?? false }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                HStack(alignment: .firstTextBaseline, spacing: 12) {
                    Text(market.active ?? "").font(.system(size: TypeScale.title, weight: .semibold)).foregroundStyle(Color.strong)
                    Text("\(market.pickVisible.count) prodotti · scegli quale").font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
                    Spacer()
                    if hasLenses, let m = market.bodyMount, JuzaClient.mountKey(m) != nil {
                        if market.mountLoading { Spinner(size: 12) }
                        Button { market.pickMountOnly.toggle() } label: {
                            Chip(text: "Solo attacco \(m)", active: market.pickMountOnly)
                        }
                        .buttonStyle(.plain)
                    }
                }
                ForEach(groups, id: \.0) { title, list in
                    VStack(alignment: .leading, spacing: 2) {
                        GroupLabel(text: title, style: .sidebar).padding(.bottom, 6)
                        // Lazy: up to 400 products, each with a photo to fetch and cut out.
                        LazyVStack(alignment: .leading, spacing: 2) {
                            ForEach(list) { p in PickRow(product: p) }
                        }
                    }
                }
                HoverRow(action: { market.runText(market.active ?? "") }) {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.quiet)
                        Text("Cerca «\(market.active ?? "")» sui mercatini senza scegliere un prodotto")
                            .font(.system(size: TypeScale.body)).foregroundStyle(Color.soft)
                    }
                    .padding(.horizontal, 10).frame(height: 34)
                }
            }
            .padding(28)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color.page)
    }
}

private struct PickRow: View {
    let product: JuzaProduct
    @ObservedObject private var market = MarketModel.shared

    var body: some View {
        let p = product
        HoverRow(action: { market.run(p.marketQuery, slug: p.slug) }) {
            HStack(spacing: 14) {
                RemoteImage(url: p.thumbURL, cutout: true, maxPixels: 240)
                    .frame(width: 64, height: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(p.name).font(.system(size: TypeScale.body, weight: .medium)).foregroundStyle(Color.strong).lineLimit(1)
                    if let s = p.summary ?? p.group {
                        Text(s).font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet).lineLimit(1)
                    }
                }
                Spacer(minLength: 12)
                if market.fitsBody(p) == false {
                    Text("altro attacco").font(.system(size: TypeScale.small)).foregroundStyle(Color.caution)
                }
                if let r = p.rating {
                    Text(String(format: "%.1f", r).replacingOccurrences(of: ".", with: ","))
                        .font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.soft)
                        .frame(width: 34, alignment: .trailing)
                }
                Text(Fmt.euro(p.price))
                    .font(.system(size: TypeScale.body)).monospacedDigit().foregroundStyle(Color.soft)
                    .frame(width: 80, alignment: .trailing)
            }
            .padding(.horizontal, 10).frame(height: 54)
        }
    }
}

// MARK: Landing (no search yet)

struct MarketLanding: View {
    @ObservedObject private var market = MarketModel.shared
    @ObservedObject private var model = AppModel.shared

    var body: some View {
        ScrollView {
            HStack(alignment: .top, spacing: 48) {
                VStack(alignment: .leading, spacing: 10) {
                    GroupLabel(text: "Lista desideri")
                    if model.library.wishlist.isEmpty {
                        Text("Cerca qualcosa e aggiungilo ai desideri: ad ogni ricerca Darkroom annota il prezzo più basso.")
                            .font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
                    }
                    ForEach(model.library.wishlist) { w in
                        WishRow(wish: w)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                VStack(alignment: .leading, spacing: 10) {
                    GroupLabel(text: "Ricerche recenti")
                    if market.recent.isEmpty {
                        Text("Nessuna ancora.").font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
                    }
                    ForEach(market.recent, id: \.self) { q in
                        HoverRow(action: { market.run(q) }) {
                            HStack {
                                Image(systemName: "clock.arrow.circlepath").font(.system(size: 11)).foregroundStyle(Color.quiet)
                                Text(q).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong)
                                Spacer()
                            }
                            .padding(.horizontal, 8).frame(height: 28)
                        }
                        .contextMenu { Button("Togli dalle recenti") { market.forget(q) } }
                    }
                    GroupLabel(text: "Fonti").padding(.top, 22)
                    VStack(alignment: .leading, spacing: 7) {
                        source("JuzaPhoto", "scheda tecnica, prezzo del nuovo, mercatino")
                        source("MPB · RCE Foto", "usato da negozio, con garanzia")
                        source("Subito · Vinted", "privati in Italia ed Europa")
                        source("eBay", Keychain.ebayKeys == nil ? "solo UE · servono le chiavi API (Impostazioni)" : "solo venditori nell'Unione europea")
                    }
                }
                .frame(width: 340, alignment: .leading)
            }
            .padding(.horizontal, 40)
            .padding(.vertical, 32)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
    }

    private func source(_ name: String, _ what: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(name).font(.system(size: TypeScale.body, weight: .medium)).foregroundStyle(Color.strong).frame(width: 120, alignment: .leading)
            Text(what).font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
        }
    }
}

struct WishRow: View {
    let wish: WishItem
    @ObservedObject private var model = AppModel.shared
    @State private var hover = false

    var body: some View {
        HStack(spacing: 14) {
            RemoteImage(url: wish.juzaSlug.map { JuzaClient.photoURL($0, size: .small) }, cutout: true, maxPixels: 200)
                .frame(width: 64, height: 44)
            VStack(alignment: .leading, spacing: 3) {
                Text(wish.query).font(.system(size: TypeScale.body, weight: .medium)).foregroundStyle(Color.strong)
                Text(wish.lastChecked.map { "Controllato \(Fmt.relative($0))" } ?? "Mai cercato")
                    .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
            }
            Spacer()
            Fact(value: Fmt.euro(wish.lastLow), label: "minimo", size: 14).frame(width: 80, alignment: .leading)
            Fact(value: Fmt.euro(wish.target), label: "obiettivo", size: 14).frame(width: 80, alignment: .leading)
            Button("Cerca") { model.search(wish.query, slug: wish.juzaSlug) }.buttonStyle(.secondary)
            IconButton(symbol: "xmark", size: 24, symbolSize: 10, label: "Togli dai desideri") {
                model.library.wishlist.removeAll { $0.id == wish.id }
            }
            .opacity(hover ? 1 : 0)
        }
        .padding(.horizontal, 10).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 6).fill(Color.white.opacity(hover ? 0.04 : 0)))
        .onHover { h in withAnimation(Motion.hover) { hover = h } }
    }
}

// MARK: Side column

struct MarketSide: View {
    @ObservedObject private var market = MarketModel.shared
    @ObservedObject private var model = AppModel.shared

    private var wish: WishItem? {
        guard let q = market.active else { return nil }
        let name = market.juza?.name.lowercased()
        return model.library.wishlist.first {
            $0.query.lowercased() == q.lowercased() || ($0.juzaSlug != nil && $0.juzaSlug == market.juza?.slug) || $0.query.lowercased() == name
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                product
                PriceBand(newPrice: market.sheet?.price ?? market.juza?.price,
                          mpb: market.shopRange(.mpb), rce: market.shopRange(.rce),
                          juza: juzaRange, stats: market.stats, target: wish?.target,
                          pending: pendingRows)
                sources
            }
            .padding(20)
        }
    }

    /// Price rows whose source has not answered yet ("…" instead of "-").
    private var pendingRows: Set<String> {
        func running(_ s: Site) -> Bool { if case .running = market.status[s] { return true }; return false }
        var p = Set<String>()
        if running(.juza) { p.insert("Juza"); if market.sheet == nil && market.juza?.price == nil { p.insert("Nuovo") } }
        if running(.mpb) { p.insert("MPB") }
        if running(.rce) { p.insert("RCE Foto") }
        if running(.subito) || running(.vinted) || running(.ebay) { p.insert("Privati") }
        return p
    }

    private var juzaRange: ClosedRange<Double>? {
        let p = market.sheet?.used.map(\.price) ?? []
        guard let lo = p.min(), let hi = p.max() else { return nil }
        return lo...hi
    }

    @ViewBuilder private var product: some View {
        if let p = market.juza {
            VStack(alignment: .leading, spacing: 10) {
                ProductShot(url: JuzaClient.photoURL(p.slug, size: .large))
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    // The shadow hangs ~14 pt below the photo: the name starts after it, not on it.
                    .padding(.bottom, 16)
                Text(market.sheet?.name ?? p.name)
                    .font(.system(size: TypeScale.title, weight: .semibold))
                    .foregroundStyle(Color.strong)
                    .fixedSize(horizontal: false, vertical: true)
                if market.sheet == nil {
                    // Room for the lines the sheet brings, so nothing below moves when it lands.
                    Text(" ").font(.system(size: TypeScale.small))
                    if p.kind == .lens { Text(" ").font(.system(size: TypeScale.small)) }
                }
                if let s = market.sheet {
                    Text(s.keyFacts.prefix(3).map(\.1).joined(separator: " · "))
                        .font(.system(size: TypeScale.small)).foregroundStyle(Color.soft)
                        .fixedSize(horizontal: false, vertical: true)
                    if let mounts = s.mounts {
                        let body = market.bodyMount
                        let fits = body.map { b in mounts.contains { $0.caseInsensitiveCompare(b) == .orderedSame } } ?? true
                        Text((mounts.count == 1 ? "Attacco " : "Attacchi ") + mounts.joined(separator: ", ")
                             + (fits ? "" : " · non per \(body ?? "")"))
                            .font(.system(size: TypeScale.small))
                            .foregroundStyle(fits ? Color.quiet : Color.caution)
                    }
                }
                HStack(spacing: 20) {
                    Fact(value: Fmt.euro(market.sheet?.price ?? p.price), label: "nuovo", size: 15)
                    if let r = market.sheet?.rating ?? p.rating {
                        Fact(value: String(format: "%.1f", r).replacingOccurrences(of: ".", with: ","), label: "voto Juza", size: 15)
                    }
                    if let n = market.sheet?.ratingCount ?? p.opinions {
                        Fact(value: "\(n)", label: "opinioni", size: 15)
                    }
                }
                // One row when it fits; otherwise "Non è questo?" goes on a line of its own
                // (in a narrow panel it squeezed the JuzaPhoto button to "JuzaP…").
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 8) {
                        actions(p)
                        Spacer(minLength: 8)
                        otherProducts
                    }
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) { actions(p) }
                        otherProducts
                    }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(market.active ?? "").font(.system(size: TypeScale.title, weight: .semibold)).foregroundStyle(Color.strong)
                Text(model.catalog.isEmpty ? "Catalogo JuzaPhoto non ancora scaricato." : "Nessun prodotto JuzaPhoto riconosciuto.")
                    .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
            }
        }
    }

    @ViewBuilder private func actions(_ p: JuzaProduct) -> some View {
        Button("JuzaPhoto") { openURL(p.pageURL) }.buttonStyle(.secondary).fixedSize()
        IconButton(symbol: wish == nil ? "star" : "star.fill", size: 28, symbolSize: 13, active: wish != nil,
                   label: wish == nil ? "Aggiungi ai desideri" : "Togli dai desideri") {
            if let w = wish { model.library.wishlist.removeAll { $0.id == w.id } }
            else { model.addWish(market.active ?? p.name, slug: p.slug, target: nil) }
        }
        if model.library.gear.contains(where: { $0.juzaSlug == p.slug }) {
            Text("Già nel corredo").font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet).fixedSize()
        } else {
            Button("Ce l'ho") { model.add(p) }.buttonStyle(.textual).help("Aggiungi all'attrezzatura").fixedSize()
        }
    }

    @ViewBuilder private var otherProducts: some View {
        if market.candidates.count > 1, let p = market.juza {
            Menu {
                ForEach(market.candidates.filter { $0.slug != p.slug }) { c in
                    Button(c.name) { market.choose(c) }
                }
            } label: {
                Text("Non è questo?").font(.system(size: TypeScale.small)).foregroundStyle(Color.soft)
            }
            .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
        }
    }

    private var sources: some View {
        VStack(alignment: .leading, spacing: 2) {
            GroupLabel(text: "Fonti").padding(.bottom, 6)
            ForEach(MarketModel.order, id: \.self) { s in
                SourceLine(site: s, state: market.status[s] ?? .idle, capped: market.capped.contains(s))
            }
        }
    }
}

struct SourceLine: View {
    let site: Site
    let state: SourceState
    var capped = false
    @ObservedObject private var market = MarketModel.shared

    var body: some View {
        HStack(spacing: 8) {
            Text(site.displayName).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong).frame(width: 84, alignment: .leading)
            switch state {
            case .idle:
                Text("-").foregroundStyle(Color.quiet)
            case .running(let n):
                Spinner(size: 10)
                if n > 0 { Text("\(n)").monospacedDigit().foregroundStyle(Color.soft) }
            case .done(let n):
                Text(n == 0 ? "nessun risultato" : "\(n)\(capped ? "+" : "")").monospacedDigit().foregroundStyle(n == 0 ? Color.quiet : Color.soft)
            case .failed(let why):
                Text(why).foregroundStyle(Color.danger).lineLimit(1)
            case .verify:
                Text("Serve una verifica").foregroundStyle(Color.caution)
                Button("Apri") { market.verification = site }.buttonStyle(.textual)
            case .linkOnly:
                Text("Chiavi API mancanti").foregroundStyle(Color.quiet)
            }
            Spacer(minLength: 0)
            if let url = siteURL {
                IconButton(symbol: "arrow.up.right", size: 22, symbolSize: 10, label: "Apri la ricerca sul sito") { openURL(url) }
            }
        }
        .font(.system(size: TypeScale.small))
        .frame(height: 26)
    }

    private var siteURL: URL? {
        guard let q = market.active else { return nil }
        switch site {
        case .juza: return market.juza?.pageURL
        case .mpb: return Shops.mpbURL(q)
        case .rce: return Shops.rceURL(q)
        case .ebay: return Shops.ebayWebURL(q)
        case .subito:
            var c = URLComponents(string: "https://www.subito.it/annunci-italia/vendita/usato/")!
            c.queryItems = [.init(name: "q", value: q)]
            return c.url
        case .vinted:
            var c = URLComponents(string: "https://www.vinted.it/catalog")!
            c.queryItems = [.init(name: "search_text", value: q)]
            return c.url
        }
    }
}

// MARK: Price band

/// Where the price stands, on one scale: new, shops (range), JuzaPhoto market (range), private
/// sellers (25th–75th percentile with the median) and the target as a vertical line.
struct PriceBand: View {
    let newPrice: Double?
    let mpb: ClosedRange<Double>?
    let rce: ClosedRange<Double>?
    let juza: ClosedRange<Double>?
    let stats: PriceStats
    let target: Double?
    /// Rows still waiting for their source.
    var pending: Set<String> = []

    private struct Row: Identifiable {
        let id: String
        let range: ClosedRange<Double>?
        let tick: Double?
        let text: String
    }

    /// Always the same five rows, in the same place: a source that answers fills its row instead
    /// of adding one, so the panel does not jump while the search runs.
    private var rows: [Row] {
        func empty(_ id: String) -> Row { Row(id: id, range: nil, tick: nil, text: pending.contains(id) ? "…" : "-") }
        var r: [Row] = []
        r.append(newPrice.map { Row(id: "Nuovo", range: nil, tick: $0, text: Fmt.euro($0)) } ?? empty("Nuovo"))
        r.append(mpb.map { Row(id: "MPB", range: $0, tick: nil, text: rangeText($0)) } ?? empty("MPB"))
        r.append(rce.map { Row(id: "RCE Foto", range: $0, tick: nil, text: rangeText($0)) } ?? empty("RCE Foto"))
        r.append(juza.map { Row(id: "Juza", range: $0, tick: nil, text: rangeText($0)) } ?? empty("Juza"))
        if let a = stats.p25, let b = stats.p75, stats.count >= 3 {
            r.append(Row(id: "Privati", range: a...max(a, b), tick: stats.median, text: "~" + Fmt.euro(stats.median)))
        } else {
            r.append(empty("Privati"))
        }
        return r
    }

    private func rangeText(_ r: ClosedRange<Double>) -> String {
        r.lowerBound == r.upperBound ? Fmt.euro(r.lowerBound) : "\(Fmt.euro(r.lowerBound)) – \(Fmt.euro(r.upperBound))"
    }

    private var scale: ClosedRange<Double>? {
        var v: [Double] = []
        for r in rows { if let x = r.range { v += [x.lowerBound, x.upperBound] }; if let t = r.tick { v.append(t) } }
        if let target { v.append(target) }
        if let low = stats.low { v.append(low) }
        guard let lo = v.min(), let hi = v.max(), hi > 0 else { return nil }
        let pad = max((hi - lo) * 0.08, hi * 0.03)
        return max(0, lo - pad)...(hi + pad)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupLabel(text: "Prezzo")
            do {
                // Before any price: an empty track, so the rows stand where they will stay.
                let scale = self.scale ?? 0...1
                VStack(spacing: 9) {
                    ForEach(rows) { row in
                        HStack(spacing: 8) {
                            Text(row.id).font(.system(size: TypeScale.small)).foregroundStyle(Color.soft).frame(width: 54, alignment: .leading)
                            GeometryReader { g in
                                let w = g.size.width
                                let x = { (v: Double) in CGFloat((v - scale.lowerBound) / (scale.upperBound - scale.lowerBound)) * w }
                                ZStack(alignment: .leading) {
                                    Capsule().fill(Color.white.opacity(0.06)).frame(height: 2)
                                    if let r = row.range {
                                        Capsule().fill(Color.white.opacity(0.55))
                                            .frame(width: max(5, x(r.upperBound) - x(r.lowerBound)), height: 5)
                                            .offset(x: x(r.lowerBound))
                                    }
                                    if let t = row.tick {
                                        RoundedRectangle(cornerRadius: 1).fill(Color.strong).frame(width: 2, height: 11).offset(x: x(t) - 1)
                                    }
                                }
                                .frame(height: 12)
                                .frame(maxHeight: .infinity)
                                // Bars glide as the scale widens. Only inside the track: the
                                // panel's own layout is never animated.
                                .animation(Motion.reduceMotion ? nil : .easeOut(duration: 0.3), value: scale)
                            }
                            .frame(height: 14)
                            Text(row.text).font(.system(size: TypeScale.micro)).monospacedDigit().foregroundStyle(Color.quiet)
                                .frame(width: 84, alignment: .trailing).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                }
                .overlay {
                    if let target {
                        GeometryReader { g in
                            let w = g.size.width - 54 - 84 - 16
                            let fx = CGFloat((target - scale.lowerBound) / (scale.upperBound - scale.lowerBound)) * w
                            Path { p in p.move(to: CGPoint(x: 62 + fx, y: -4)); p.addLine(to: CGPoint(x: 62 + fx, y: g.size.height + 4)) }
                                .stroke(Color.caution.opacity(0.8), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                        }
                        .allowsHitTesting(false)
                    }
                }
                HStack(spacing: 14) {
                    if let low = stats.low { legend("minimo privati", Fmt.euro(low)) }
                    if stats.count > 0 { legend("annunci", "\(stats.count)") }
                    if let target { legend("obiettivo", Fmt.euro(target)) }
                }
                // The line keeps its height while empty.
                .frame(height: 16, alignment: .leading)
                .padding(.top, 4)
            }
        }
    }

    private func legend(_ label: String, _ value: String) -> some View {
        HStack(spacing: 4) {
            Text(value).font(.system(size: TypeScale.small, weight: .medium)).monospacedDigit().foregroundStyle(Color.strong)
            Text(label).font(.system(size: TypeScale.micro)).foregroundStyle(Color.quiet)
        }
    }
}

// MARK: Results

struct MarketResults: View {
    @ObservedObject private var market = MarketModel.shared

    var body: some View {
        let list = market.visible
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 12) {
                        let shopsCount = list.filter { $0.isBusiness == true }.count
                        GroupLabel(text: shopsCount == 0 ? "Annunci · \(list.count)" : "Annunci · \(list.count) · \(shopsCount) da negozi")
                        Spacer()
                        Toggle(isOn: $market.cleanOnly) { EmptyView() }
                        .toggleStyle(MatteSwitchStyle())
                        .help("Nasconde accessori, ricambi, oggetti rotti e prezzi sospetti")
                        Text("Solo annunci puliti").font(.system(size: TypeScale.small)).foregroundStyle(Color.soft)
                        MattePopup(selection: $market.sort, options: MarketSort.allCases.map { ($0, $0.title) })
                    }
                    if list.isEmpty {
                        Text(market.running ? "Cerco su JuzaPhoto, nei negozi, su Subito, Vinted ed eBay…" : "Nessun annuncio con questi filtri.")
                            .font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
                            .padding(.vertical, 30)
                            .frame(maxWidth: .infinity)
                    } else {
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190, maximum: 260), spacing: 18, alignment: .top)], alignment: .leading, spacing: 22) {
                            ForEach(list) { l in ListingTile(listing: l) }
                        }
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.vertical, 22)
        }
    }
}

/// A private listing: the photo, the price, the title, where. No card behind it.
struct ListingTile: View {
    let listing: Listing
    @State private var hover = false

    var body: some View {
        Button { openURL(listing.url) } label: {
            VStack(alignment: .leading, spacing: 7) {
                Color.well
                    .aspectRatio(4 / 3, contentMode: .fit)
                    .overlay { RemoteImage(url: listing.imageURLs.first, contentMode: .fill, maxPixels: 600) }
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(Color.white.opacity(hover ? 0.22 : 0.06), lineWidth: 1))
                    .overlay(alignment: .topLeading) {
                        if let w = warning {
                            Text(w).font(.system(size: TypeScale.micro, weight: .medium)).foregroundStyle(Color.strong)
                                .padding(.horizontal, 6).frame(height: 18)
                                .background(Capsule().fill(Color.black.opacity(0.65)))
                                .padding(7)
                        }
                    }
                HStack(alignment: .firstTextBaseline) {
                    Text(listing.price.map { Fmt.euro($0.amount) } ?? "Prezzo da chiedere")
                        .font(.system(size: TypeScale.panel, weight: .semibold)).monospacedDigit().foregroundStyle(Color.strong)
                    Spacer(minLength: 4)
                    Text(listing.site.displayName).font(.system(size: TypeScale.micro)).foregroundStyle(Color.quiet)
                }
                Text(listing.title).font(.system(size: 12)).foregroundStyle(Color.soft).lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                Text(place).font(.system(size: TypeScale.micro)).foregroundStyle(Color.quiet).lineLimit(1)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.hover) { hover = h } }
        .contextMenu { Button("Copia link") { copyToPasteboard(listing.url.absoluteString) } }
        .help(listing.title)
    }

    private var warning: String? {
        if listing.flags.contains(.lowPrice) { return "Prezzo sospetto" }
        if listing.isBusiness == true { return "Negozio" }
        if listing.likelyAccessory { return "Forse accessorio" }
        if listing.match < .variant { return "Solo nella descrizione" }
        if TraitDetector.traits(of: listing).contains(where: \.isProblem) { return "Guasto o ricambi" }
        return nil
    }

    private var place: String {
        var parts: [String] = []
        if let c = listing.condition, !c.isEmpty { parts.append(c) }
        if let l = listing.location, !l.isEmpty { parts.append(l) }
        else if let c = listing.countryCode { parts.append(c) }
        if let d = listing.postedAt { parts.append(Fmt.relative(d)) }
        return parts.isEmpty ? " " : parts.joined(separator: " · ")
    }
}

// MARK: Verification

/// The site's own page, where the user solves the human check. Darkroom never solves it.
struct VerificationSheet: View {
    let site: Site
    @ObservedObject private var market = MarketModel.shared

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(site.displayName) chiede una verifica")
                        .font(.system(size: TypeScale.title, weight: .semibold)).foregroundStyle(Color.strong)
                    Text("Completala qui sotto, poi premi Riprova.")
                        .font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
                }
                Spacer()
                Button("Annulla") { market.releaseVerification(); market.verification = nil }
                    .buttonStyle(.secondary).keyboardShortcut(.cancelAction)
                Button("Riprova") { market.verificationDone() }.buttonStyle(.primary)
            }
            .padding(.horizontal, 20).padding(.vertical, 14)
            Hairline()
            WebViewHost(webView: market.browser.webView)
        }
        .frame(minWidth: 560, idealWidth: 920, maxWidth: 960, minHeight: 380, idealHeight: 680, maxHeight: 700)
        .background(Color.window)
        .onAppear {
            market.holdForVerification()
            let url: URL? = site == .mpb ? Shops.mpbURL(market.active ?? "") : URL(string: "https://\(market.browser.host)/")
            if let url { market.browser.webView.load(URLRequest(url: url)) }
        }
        .onDisappear { market.releaseVerification() }
    }
}

struct WebViewHost: NSViewRepresentable {
    let webView: WKWebView

    func makeNSView(context: Context) -> NSView {
        let container = NSView()
        webView.removeFromSuperview()
        webView.translatesAutoresizingMaskIntoConstraints = false
        container.addSubview(webView)
        NSLayoutConstraint.activate([
            webView.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            webView.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            webView.topAnchor.constraint(equalTo: container.topAnchor),
            webView.bottomAnchor.constraint(equalTo: container.bottomAnchor),
        ])
        return container
    }

    func updateNSView(_ nsView: NSView, context: Context) {}

    static func dismantleNSView(_ nsView: NSView, coordinator: ()) {
        // The browser keeps working off screen for the next searches.
        if let web = nsView.subviews.first as? WKWebView {
            web.removeFromSuperview()
            web.translatesAutoresizingMaskIntoConstraints = true
            web.frame = NSRect(x: 0, y: 0, width: 1280, height: 900)
        }
    }
}
