import DarkroomCore
import SwiftUI

/// The gear: a list on the `window` plane, the selected piece on the `page` plane with its
/// JuzaPhoto sheet, the user's own copy (serial, price paid, shutter count...), the archive
/// entries about it and what owners say.
struct GearView: View {
    @ObservedObject private var model = AppModel.shared

    var body: some View {
        HStack(spacing: 0) {
            list
                .frame(width: 270)
                .background(Color.window)
            Hairline(vertical: true)
            Group {
                if let g = model.gear(model.selectedGear) {
                    GearDetail(item: g).id(g.id)
                } else {
                    EmptyNote(symbol: "camera", text: "Aggiungi la tua attrezzatura dal catalogo JuzaPhoto.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.page)
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(GearKind.allCases, id: \.self) { kind in
                        let items = model.library.gear.filter { $0.kind == kind }
                        if !items.isEmpty {
                            GroupLabel(text: kind.title, style: .sidebar)
                                .padding(.horizontal, 14)
                                .padding(.top, 18)
                                .padding(.bottom, 6)
                            ForEach(items) { g in
                                HoverRow(selected: model.selectedGear == g.id, action: { model.selectedGear = g.id }) {
                                    HStack(spacing: 10) {
                                        ZStack {
                                            if let slug = g.juzaSlug {
                                                RemoteImage(url: JuzaClient.photoURL(slug, size: .large), cutout: true, maxPixels: 600)
                                            } else {
                                                Image(systemName: "shippingbox").font(.system(size: 13)).foregroundStyle(Color.quiet)
                                            }
                                        }
                                        .frame(width: 42, height: 32)
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(g.name).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong).lineLimit(1)
                                            if g.isPrimary {
                                                Text("Principale").font(.system(size: TypeScale.micro)).foregroundStyle(Color.quiet)
                                            } else if let s = model.sheet(for: g), let f = s.value("Focale") {
                                                Text(f + (s.maxAperture.map { "  ·  f/\($0)" } ?? "")).font(.system(size: TypeScale.micro)).monospacedDigit().foregroundStyle(Color.quiet)
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 14)
                                    .frame(height: 46)
                                }
                            }
                        }
                    }
                }
                .padding(.bottom, 12)
            }
            Hairline()
            HStack {
                Button { model.showAddGear = true } label: {
                    Label("Aggiungi", systemImage: "plus").labelStyle(.titleAndIcon)
                }
                .buttonStyle(.textual)
                Spacer()
            }
            .padding(.horizontal, 8)
            .frame(height: 40)
        }
    }
}

struct GearDetail: View {
    @ObservedObject private var model = AppModel.shared
    @State var item: GearItem

    private var sheet: JuzaSheet? { model.sheet(for: item) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                header
                Hairline()
                HStack(alignment: .top, spacing: 0) {
                    specs.frame(maxWidth: .infinity, alignment: .topLeading)
                    Hairline(vertical: true)
                    side.frame(width: 360, alignment: .topLeading)
                }
            }
        }
        .onChange(of: item) { _, new in model.update(new) }
    }

    // MARK: Header

    private var header: some View {
        HStack(alignment: .center, spacing: 36) {
            ZStack {
                if let slug = item.juzaSlug {
                    ProductShot(url: JuzaClient.photoURL(slug, size: .large))
                } else {
                    Image(systemName: "shippingbox").font(.system(size: 40, weight: .ultraLight)).foregroundStyle(Color.quiet)
                }
            }
            .frame(width: 340, height: 230)

            VStack(alignment: .leading, spacing: 0) {
                GroupLabel(text: item.kind.singular + (item.isPrimary ? " · principale" : ""), style: .sidebar)
                Text(sheet?.name ?? item.name)
                    .font(.system(size: 26, weight: .semibold))
                    .foregroundStyle(Color.strong)
                    .lineLimit(2)
                    .padding(.top, 8)
                if let intro = sheet?.intro {
                    Text(intro)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.soft)
                        .lineLimit(3)
                        .padding(.top, 8)
                }
                HStack(spacing: 28) {
                    if let r = sheet?.rating {
                        Fact(value: String(format: "%.1f", r).replacingOccurrences(of: ".", with: ","), label: "voto su \(sheet?.ratingCount ?? 0) opinioni")
                    }
                    if let p = sheet?.price { Fact(value: Fmt.euro(p), label: "prezzo a nuovo") }
                    if let low = sheet?.used.map(\.price).min() { Fact(value: Fmt.euro(low), label: "minimo mercatino Juza") }
                }
                .padding(.top, 18)
                HStack(spacing: 8) {
                    Button("Cerca usato") { model.search(item.name, slug: item.juzaSlug) }.buttonStyle(.secondary)
                    if let s = sheet { Button("JuzaPhoto") { openURL(s.pageURL) }.buttonStyle(.textual) }
                    Menu {
                        ForEach(EntryKind.allCases, id: \.self) { k in
                            Button(k.singular) { model.selectedGear = item.id; model.newEntry(k) }
                        }
                    } label: { Text("Nuova voce").font(.system(size: TypeScale.body, weight: .medium)) }
                        .menuStyle(.button).buttonStyle(.textual).menuIndicator(.hidden).fixedSize()
                    Spacer()
                    Menu {
                        if item.kind == .body && !item.isPrimary {
                            Button("Mostra in Home come principale") { model.setPrimary(item.id); item.isPrimary = true }
                        }
                        if let slug = item.juzaSlug { Button("Aggiorna la scheda") { model.loadSheet(slug, refresh: true) } }
                        Divider()
                        Button("Togli dall'attrezzatura") { model.remove(item.id) }
                    } label: { IconFace(symbol: "ellipsis", size: 28, symbolSize: 13) }
                        .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                }
                .padding(.top, 20)
            }
        }
        .padding(.horizontal, 32)
        .padding(.vertical, 24)
        .background(Color.well)
    }

    // MARK: Specs

    @ViewBuilder
    private var specs: some View {
        if let s = sheet {
            VStack(alignment: .leading, spacing: 22) {
                ForEach(s.sections, id: \.title) { sec in
                    VStack(alignment: .leading, spacing: 0) {
                        GroupLabel(text: sec.title).padding(.horizontal, 32).padding(.bottom, 6)
                        ForEach(Array(sec.rows.enumerated()), id: \.offset) { i, r in
                            HStack(alignment: .firstTextBaseline, spacing: 16) {
                                Text(r.label)
                                    .font(.system(size: TypeScale.small))
                                    .foregroundStyle(Color.soft)
                                    .frame(width: 170, alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(r.value).font(.system(size: TypeScale.body)).monospacedDigit().foregroundStyle(Color.strong)
                                        .textSelection(.enabled)
                                    if let n = r.note { Text(n).font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet) }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 32)
                            .padding(.vertical, 5)
                            .background(i % 2 == 1 ? Color.stripe : .clear)
                        }
                    }
                }
                Text("Dati da JuzaPhoto, letti il \(Fmt.date(s.fetchedAt)).")
                    .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
                    .padding(.horizontal, 32)
            }
            .padding(.vertical, 24)
        } else if let slug = item.juzaSlug {
            VStack(alignment: .leading, spacing: 12) {
                if let err = model.sheetErrors[slug] {
                    Text(err).font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
                    Button("Riprova") { model.loadSheet(slug, refresh: true) }.buttonStyle(.secondary)
                } else {
                    HStack(spacing: 8) { Spinner(); Text("Leggo la scheda tecnica").font(.system(size: 12)).foregroundStyle(Color.quiet) }
                }
            }
            .padding(32)
            .onAppear { model.loadSheet(slug) }
        } else {
            Text("Aggiunto a mano: nessuna scheda tecnica.").font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet).padding(32)
        }
    }

    // MARK: Side: my copy, archive, opinions, Juza market

    private var side: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                GroupLabel(text: "Esemplare")
                field("Nome", text: $item.name)
                field("Numero di serie", text: $item.serial)
                field("Firmware", text: $item.firmware)
                HStack(spacing: 10) {
                    numberField("Pagato (€)", value: $item.pricePaid)
                    if item.kind == .body {
                        intField("Scatti", value: $item.shutterCount)
                    }
                }
                HStack(spacing: 8) {
                    Text("Acquistato").font(.system(size: TypeScale.small)).foregroundStyle(Color.soft).frame(width: 74, alignment: .leading)
                    if let d = item.purchased {
                        DatePicker("", selection: Binding(get: { d }, set: { item.purchased = $0 }), displayedComponents: .date)
                            .labelsHidden().datePickerStyle(.field).environment(\.locale, Locale(identifier: "it_IT"))
                        Button("Togli") { item.purchased = nil }.buttonStyle(.textual)
                    } else {
                        Button("Imposta data") { item.purchased = Date() }.buttonStyle(.textual)
                    }
                }
                MatteTextEditor(text: $item.notes, placeholder: "Note: difetti, accessori inclusi, dove l'hai preso…", minHeight: 70)
            }

            let linked = model.entries(for: item.id)
            VStack(alignment: .leading, spacing: 4) {
                GroupLabel(text: "Archivio").padding(.bottom, 4)
                if linked.isEmpty {
                    Text("Nessuna voce collegata.").font(.system(size: 12)).foregroundStyle(Color.quiet)
                }
                ForEach(linked) { e in EntryLine(entry: e).padding(.horizontal, -12) }
            }

            if let s = sheet, !s.reviews.isEmpty {
                VStack(alignment: .leading, spacing: 14) {
                    GroupLabel(text: "Recensioni")
                    ForEach(Array(s.reviews.prefix(4).enumerated()), id: \.offset) { _, r in
                        VStack(alignment: .leading, spacing: 4) {
                            if let p = r.pro { proLine("+", p) }
                            if let c = r.contro { proLine("-", c) }
                            Text("\(r.author), \(r.date)").font(.system(size: TypeScale.micro)).foregroundStyle(Color.quiet)
                        }
                    }
                    Button("Tutte le opinioni su JuzaPhoto") { openURL(URL(string: s.pageURL.absoluteString + "#opinioni")!) }
                        .buttonStyle(.textual).padding(.leading, -8)
                }
            }

            if let s = sheet, !s.used.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    GroupLabel(text: "Mercatino JuzaPhoto").padding(.bottom, 4)
                    ForEach(s.used, id: \.url) { u in
                        HoverRow(action: { openURL(u.url) }) {
                            HStack {
                                Text(u.seller).font(.system(size: 12)).foregroundStyle(Color.soft)
                                Spacer()
                                Text(Fmt.euro(u.price)).font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Color.strong)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                        }
                        .padding(.horizontal, -8)
                    }
                }
            }
        }
        .padding(24)
    }

    private func proLine(_ sign: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(sign).font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.quiet).frame(width: 8)
            Text(text).font(.system(size: 12)).foregroundStyle(Color.soft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private func field(_ label: String, text: Binding<String>) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: TypeScale.small)).foregroundStyle(Color.soft).frame(width: 74, alignment: .leading)
            MatteField(placeholder: "-", text: text)
        }
    }

    private func numberField(_ label: String, value: Binding<Double?>) -> some View {
        field(label, text: Binding(
            get: { value.wrappedValue.map { String(Int($0)) } ?? "" },
            set: { value.wrappedValue = HTML.euros($0) }))
    }

    private func intField(_ label: String, value: Binding<Int?>) -> some View {
        HStack(spacing: 8) {
            Text(label).font(.system(size: TypeScale.small)).foregroundStyle(Color.soft)
            MatteField(placeholder: "-", text: Binding(
                get: { value.wrappedValue.map(String.init) ?? "" },
                set: { value.wrappedValue = Int($0.filter(\.isNumber)) }))
        }
    }
}

/// Picker over the JuzaPhoto catalogue (3,500 bodies and lenses), downloaded once a month.
struct AddGearSheet: View {
    @ObservedObject private var model = AppModel.shared
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var kind: GearKind? = nil
    @State private var manualKind: GearKind = .accessory
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("Aggiungi attrezzatura").font(.system(size: TypeScale.title, weight: .semibold)).foregroundStyle(Color.strong)
                Spacer()
                IconButton(symbol: "xmark", size: 26, symbolSize: 12, label: "Chiudi") { dismiss() }
            }
            .padding(.horizontal, 20).padding(.top, 18).padding(.bottom, 14)

            HStack(spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.quiet)
                    TextField("", text: $query, prompt: Text("Modello: z6 iii, 24-70, sigma 35…").foregroundStyle(Color.quiet))
                        .textFieldStyle(.plain).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong)
                        .focused($focused)
                        .onSubmit { if let first = results.first { add(first) } }
                }
                .padding(.horizontal, 9).frame(height: 30)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.well))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(focused ? Color.lineStrong : Color.line, lineWidth: 1))
                MatteSegmented(selection: $kind, options: [(nil, "Tutto"), (.body, "Corpi"), (.lens, "Obiettivi")])
                    .frame(width: 230)
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
            Hairline()

            ZStack {
                if let p = model.catalogProgress {
                    VStack(spacing: 12) {
                        Text("Scarico il catalogo di JuzaPhoto, una pagina per marca").font(.system(size: TypeScale.body)).foregroundStyle(Color.soft)
                        MatteProgress(value: Double(p.0) / Double(max(1, p.1))).frame(width: 260)
                        Text("\(p.0) di \(p.1) · si aggiorna da solo una volta al mese").font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet)
                    }
                } else if let e = model.catalogError {
                    VStack(spacing: 12) {
                        Text(e).font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet)
                        Button("Riprova") { model.ensureCatalog() }.buttonStyle(.secondary)
                    }
                } else if query.trimmingCharacters(in: .whitespaces).isEmpty {
                    EmptyNote(text: "Scrivi marca o modello: il catalogo è sul Mac, la ricerca è istantanea.")
                } else if results.isEmpty {
                    EmptyNote(text: "Nessun modello con questo nome. Puoi aggiungerlo a mano qui sotto.")
                } else {
                    ScrollView {
                        LazyVStack(spacing: 0) {
                            ForEach(Array(results.enumerated()), id: \.element.id) { i, p in
                                HoverRow(action: { add(p) }) {
                                    HStack(spacing: 12) {
                                        RemoteImage(url: p.thumbURL, maxPixels: 200)
                                            .frame(width: 56, height: 40)
                                            .background(Color.white.opacity(0.9))
                                            .clipShape(RoundedRectangle(cornerRadius: 4))
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(p.name).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong)
                                            Text([p.kind.singular, p.group, p.summary].compactMap { $0 }.joined(separator: "  ·  "))
                                                .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet).lineLimit(1)
                                        }
                                        Spacer()
                                        if let r = p.rating {
                                            Text(String(format: "%.1f", r)).font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.soft)
                                        }
                                        if let pr = p.price {
                                            Text(Fmt.euro(pr)).font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.soft).frame(width: 70, alignment: .trailing)
                                        }
                                        if model.library.gear.contains(where: { $0.juzaSlug == p.slug }) {
                                            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.soft)
                                        }
                                    }
                                    .padding(.horizontal, 20).frame(height: 50)
                                    .background(i % 2 == 1 ? Color.stripe : .clear)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            Hairline()
            HStack(spacing: 8) {
                Text("Non c'è?").font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
                MattePopup(selection: $manualKind, options: GearKind.allCases.map { ($0, $0.singular) })
                Button("Aggiungi «\(query.isEmpty ? "…" : query)» a mano") {
                    model.addManual(name: query.trimmingCharacters(in: .whitespaces), kind: manualKind)
                    dismiss()
                }
                .buttonStyle(.textual)
                .disabled(query.trimmingCharacters(in: .whitespaces).isEmpty)
                Spacer()
            }
            .padding(.horizontal, 16).frame(height: 44)
        }
        .frame(width: 680, height: 560)
        .background(Color.page)
        .onAppear {
            model.ensureCatalog()
            focused = true
        }
    }

    private var results: [JuzaProduct] { model.searchCatalog(query, kind: kind) }

    private func add(_ p: JuzaProduct) {
        model.add(p)
        dismiss()
    }
}
