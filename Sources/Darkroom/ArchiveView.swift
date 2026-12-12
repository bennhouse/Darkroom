import DarkroomCore
import SwiftUI

enum ArchiveFilter: Hashable {
    case all, pinned
    case kind(EntryKind)
    case gear(UUID)
    case tag(String)
}

/// Procedures, export presets, picture profile recipes, camera settings and notes: filters on the
/// `window` plane, the list and the editor on `page`.
struct ArchiveView: View {
    @ObservedObject private var model = AppModel.shared
    @State private var filter: ArchiveFilter = .all
    @State private var query = ""

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 210).background(Color.window)
            Hairline(vertical: true)
            list.frame(width: 320).background(Color.page)
            Hairline(vertical: true)
            Group {
                if let e = model.entry(model.selectedEntry) {
                    EntryEditor(entry: e).id(e.id)
                } else {
                    EmptyNote(symbol: "tray", text: "Scegli una voce o creane una nuova.")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color.page)
        }
    }

    // MARK: Sidebar

    private var sidebar: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 1) {
                filterRow(.all, "Tutto", "tray.full", model.library.entries.count)
                filterRow(.pinned, "In evidenza", "pin", model.library.entries.filter(\.pinned).count)
                GroupLabel(text: "Tipo", style: .sidebar).padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 4)
                ForEach(EntryKind.allCases, id: \.self) { k in
                    filterRow(.kind(k), k.title, k.symbol, model.library.entries.filter { $0.kind == k }.count)
                }
                if !model.library.gear.isEmpty {
                    GroupLabel(text: "Attrezzatura", style: .sidebar).padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 4)
                    ForEach(model.library.gear) { g in
                        filterRow(.gear(g.id), g.name, g.kind == .lens ? "camera.aperture" : "camera", model.entries(for: g.id).count)
                    }
                }
                let tags = Array(Set(model.library.entries.flatMap(\.tags))).sorted()
                if !tags.isEmpty {
                    GroupLabel(text: "Etichette", style: .sidebar).padding(.horizontal, 14).padding(.top, 16).padding(.bottom, 8)
                    FlowLayout(spacing: 6) {
                        ForEach(tags, id: \.self) { t in
                            Button { filter = filter == .tag(t) ? .all : .tag(t) } label: { Chip(text: "#" + t, active: filter == .tag(t)) }
                                .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 14)
                }
            }
            .padding(.vertical, 12)
        }
    }

    private func filterRow(_ f: ArchiveFilter, _ title: String, _ symbol: String, _ count: Int) -> some View {
        HoverRow(selected: filter == f, action: { filter = f }) {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(filter == f ? Color.strong : Color.soft).frame(width: 18)
                Text(title).font(.system(size: TypeScale.body)).foregroundStyle(Color.strong).lineLimit(1)
                Spacer(minLength: 4)
                Text("\(count)").font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet)
            }
            .padding(.horizontal, 14)
            .frame(height: 28)
        }
    }

    // MARK: List

    private var visible: [Entry] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return model.library.entries.filter { e in
            let ok: Bool
            switch filter {
            case .all: ok = true
            case .pinned: ok = e.pinned
            case .kind(let k): ok = e.kind == k
            case .gear(let g): ok = e.gear.contains(g)
            case .tag(let t): ok = e.tags.contains(t)
            }
            return ok && (q.isEmpty || e.plainText.lowercased().contains(q))
        }
    }

    private var list: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Color.quiet)
                    TextField("", text: $query, prompt: Text("Cerca nell'archivio").foregroundStyle(Color.quiet))
                        .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(Color.strong)
                        .onExitCommand { query = "" }
                }
                .padding(.horizontal, 8).frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.well))
                .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(Color.line, lineWidth: 1))
                Menu {
                    ForEach(EntryKind.allCases, id: \.self) { k in
                        Button { newEntry(k) } label: { Label(k.singular, systemImage: k.symbol) }
                    }
                } label: { IconFace(symbol: "plus", size: 28, symbolSize: 13) }
                    .menuStyle(.button).buttonStyle(.plain).menuIndicator(.hidden).fixedSize()
                    .help("Nuova voce")
            }
            .padding(.horizontal, 12)
            .frame(height: 48)
            Hairline()
            let items = visible
            if items.isEmpty {
                EmptyNote(text: query.isEmpty ? "Niente qui." : "Nessuna voce con «\(query)».")
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { i, e in
                            HoverRow(selected: model.selectedEntry == e.id, action: { model.selectedEntry = e.id }) {
                                HStack(alignment: .top, spacing: 10) {
                                    Image(systemName: e.kind.symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.soft).frame(width: 18).padding(.top, 2)
                                    VStack(alignment: .leading, spacing: 3) {
                                        HStack(spacing: 6) {
                                            Text(e.title.isEmpty ? "Senza titolo" : e.title)
                                                .font(.system(size: TypeScale.body, weight: .medium))
                                                .foregroundStyle(e.title.isEmpty ? Color.quiet : Color.strong).lineLimit(1)
                                            if e.pinned { Image(systemName: "pin.fill").font(.system(size: 8)).foregroundStyle(Color.quiet) }
                                        }
                                        Text(e.summary.isEmpty ? e.kind.singular : e.summary)
                                            .font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                    if e.kind == .procedure, !e.steps.isEmpty {
                                        Text("\(e.steps.filter(\.done).count)/\(e.steps.count)")
                                            .font(.system(size: TypeScale.micro)).monospacedDigit().foregroundStyle(Color.quiet).padding(.top, 3)
                                    }
                                }
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(i % 2 == 1 && model.selectedEntry != e.id ? Color.stripe : .clear)
                            }
                        }
                    }
                }
            }
        }
    }

    private func newEntry(_ k: EntryKind) {
        query = ""
        model.newEntry(k)
        if case .kind(let current) = filter, current != k { filter = .kind(k) }
        if case .pinned = filter { filter = .all }
        if case .tag = filter { filter = .all }
    }
}

/// Edits one entry in place; every change goes back to the library (saved shortly after).
struct EntryEditor: View {
    @ObservedObject private var model = AppModel.shared
    @State var entry: Entry
    @State private var tagText = ""
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    head
                    if !entry.fields.isEmpty || (entry.kind != .note && entry.kind != .procedure) { fields }
                    if entry.kind == .procedure || !entry.steps.isEmpty { steps }
                    notes
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 26)
                .frame(maxWidth: 820, alignment: .leading)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            Hairline()
            footer
        }
        .onAppear {
            tagText = entry.tags.joined(separator: ", ")
            if entry.title.isEmpty { titleFocused = true }
        }
        .onChange(of: entry) { _, new in model.update(new) }
    }

    // MARK: Head

    private var head: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MattePopup(selection: $entry.kind, options: EntryKind.allCases.map { ($0, $0.singular) })
                Spacer()
                IconButton(symbol: entry.pinned ? "pin.fill" : "pin", size: 28, symbolSize: 13, active: entry.pinned,
                           label: entry.pinned ? "Togli da In evidenza" : "Metti in evidenza (Home)") { entry.pinned.toggle() }
            }
            TextField("", text: $entry.title, prompt: Text("Titolo").foregroundStyle(Color.quiet), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.strong)
                .focused($titleFocused)
            TextField("", text: $entry.summary, prompt: Text("Una riga: a cosa serve").foregroundStyle(Color.quiet))
                .textFieldStyle(.plain)
                .font(.system(size: TypeScale.body))
                .foregroundStyle(Color.soft)
            HStack(spacing: 6) {
                ForEach(model.library.gear) { g in
                    let on = entry.gear.contains(g.id)
                    Button {
                        if on { entry.gear.removeAll { $0 == g.id } } else { entry.gear.append(g.id) }
                    } label: { Chip(text: g.name, active: on) }
                        .buttonStyle(.plain)
                        .help(on ? "Scollega" : "Collega a \(g.name)")
                }
            }
            .padding(.top, 4)
            HStack(spacing: 8) {
                Text("Etichette").font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
                TextField("", text: $tagText, prompt: Text("video, nikon, social").foregroundStyle(Color.quiet))
                    .textFieldStyle(.plain).font(.system(size: 12)).foregroundStyle(Color.soft)
                    .onChange(of: tagText) { _, t in
                        entry.tags = t.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces).lowercased().replacingOccurrences(of: "#", with: "") }.filter { !$0.isEmpty }
                    }
            }
        }
    }

    // MARK: Fields

    private var fields: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                GroupLabel(text: entry.kind == .procedure ? "Dati" : "Valori")
                Spacer()
                Button("Copia tutti") { copyToPasteboard(entry.fields.map { "\($0.label): \($0.value)" }.joined(separator: "\n")) }
                    .buttonStyle(.textual)
                    .disabled(entry.fields.isEmpty)
            }
            .padding(.bottom, 6)
            ForEach(Array($entry.fields.enumerated()), id: \.element.id) { i, $f in
                FieldRow(field: $f, striped: i % 2 == 1) { entry.fields.removeAll { $0.id == f.id } }
            }
            Button { entry.fields.append(EntryField("", "")) } label: { Label("Aggiungi riga", systemImage: "plus") }
                .buttonStyle(.textual)
                .padding(.top, 6)
                .padding(.leading, -8)
        }
    }

    // MARK: Steps

    private var steps: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                GroupLabel(text: "Passaggi")
                if !entry.steps.isEmpty {
                    let done = entry.steps.filter(\.done).count
                    MatteProgress(value: Double(done) / Double(entry.steps.count)).frame(width: 90)
                    Text("\(done) di \(entry.steps.count)").font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet)
                }
                Spacer()
                Button("Ricomincia") { for i in entry.steps.indices { entry.steps[i].done = false } }
                    .buttonStyle(.textual)
                    .disabled(!entry.steps.contains(where: \.done))
            }
            .padding(.bottom, 8)
            ForEach(Array($entry.steps.enumerated()), id: \.element.id) { i, $s in
                StepRow(step: $s, number: i + 1) { entry.steps.removeAll { $0.id == s.id } }
            }
            Button { entry.steps.append(EntryStep("")) } label: { Label("Aggiungi passaggio", systemImage: "plus") }
                .buttonStyle(.textual)
                .padding(.top, 6)
                .padding(.leading, -8)
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            GroupLabel(text: "Note")
            MatteTextEditor(text: $entry.body, placeholder: "Perché, quando, cosa ricordare…", minHeight: entry.kind == .note ? 260 : 110)
        }
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Text("Modificata \(Fmt.relative(entry.updated))").font(.system(size: TypeScale.small)).foregroundStyle(Color.quiet)
            Spacer()
            Button("Copia come testo") { copyToPasteboard(entry.plainText) }.buttonStyle(.textual)
            Button("Duplica") { model.duplicate(entry.id) }.buttonStyle(.textual)
            Button("Elimina") { model.deleteEntry(entry.id) }.buttonStyle(.textual)
        }
        .padding(.horizontal, 20)
        .frame(height: 44)
        .background(Color.window)
    }
}

struct FieldRow: View {
    @Binding var field: EntryField
    var striped: Bool
    let onDelete: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(spacing: 14) {
            TextField("", text: $field.label, prompt: Text("Voce").foregroundStyle(Color.quiet))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Color.soft)
                .frame(width: 190, alignment: .leading)
            TextField("", text: $field.value, prompt: Text("Valore").foregroundStyle(Color.quiet), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: TypeScale.body))
                .monospacedDigit()
                .foregroundStyle(Color.strong)
            Spacer(minLength: 0)
            IconButton(symbol: "xmark", size: 24, symbolSize: 10, label: "Togli la riga", action: onDelete)
                .opacity(hover ? 1 : 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(hover ? 0.04 : striped ? 0.02 : 0)))
        .onHover { h in withAnimation(Motion.hover) { hover = h } }
    }
}

struct StepRow: View {
    @Binding var step: EntryStep
    let number: Int
    let onDelete: () -> Void
    @State private var hover = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Button { withAnimation(Motion.hover) { step.done.toggle() } } label: {
                ZStack {
                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                        .fill(step.done ? Color.strong : Color.well)
                        .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(step.done ? .clear : Color.lineStrong, lineWidth: 1))
                    if step.done {
                        Image(systemName: "checkmark").font(.system(size: 9, weight: .bold)).foregroundStyle(Color(white: 0.1))
                    }
                }
                .frame(width: 15, height: 15)
                // A fixed baseline: with the checkmark inside, the box would take the symbol's and drop.
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
                .offset(y: 2)
            }
            .buttonStyle(.plain)
            Text("\(number)").font(.system(size: TypeScale.small)).monospacedDigit().foregroundStyle(Color.quiet).frame(width: 16, alignment: .trailing)
            TextField("", text: $step.text, prompt: Text("Passaggio").foregroundStyle(Color.quiet), axis: .vertical)
                .textFieldStyle(.plain)
                .font(.system(size: TypeScale.body))
                .foregroundStyle(step.done ? Color.quiet : Color.strong)
                .strikethrough(step.done, color: Color.quiet)
            Spacer(minLength: 0)
            IconButton(symbol: "xmark", size: 22, symbolSize: 10, label: "Togli il passaggio", action: onDelete)
                .opacity(hover ? 1 : 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(RoundedRectangle(cornerRadius: 5).fill(Color.white.opacity(hover ? 0.04 : 0)))
        .onHover { h in withAnimation(Motion.hover) { hover = h } }
    }
}

/// Wraps its children onto new lines (tags).
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 400
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > width, x > 0 { x = 0; y += row + spacing; row = 0 }
            x += sz.width + spacing
            row = max(row, sz.height)
        }
        return CGSize(width: width, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, row: CGFloat = 0
        for s in subviews {
            let sz = s.sizeThatFits(.unspecified)
            if x + sz.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += row + spacing; row = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(sz))
            x += sz.width + spacing
            row = max(row, sz.height)
        }
    }
}
