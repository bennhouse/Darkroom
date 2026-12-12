import AppKit
import DarkroomCore
import SwiftUI

struct RootView: View {
    @ObservedObject private var model = AppModel.shared

    var body: some View {
        VStack(spacing: 0) {
            TopBar()
            Hairline()
            ZStack {
                switch model.section {
                case .home: HomeView()
                case .gear: GearView()
                case .archive: ArchiveView()
                case .market: MarketView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Color.window)
        .ignoresSafeArea()
        .frame(minWidth: 1060, minHeight: 700)
        .background(WindowHook { WindowChrome.configure($0) })
        .sheet(isPresented: $model.showAddGear) { AddGearSheet() }
    }
}

/// 40 pt bar on the `window` plane: traffic lights, the four sections, a quick search for used gear.
struct TopBar: View {
    @ObservedObject private var model = AppModel.shared
    @State private var query = ""
    @FocusState private var searching: Bool
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        ZStack {
            DragArea()
            HStack(spacing: 0) {
                Color.clear.frame(width: WindowChrome.lightsWidth, height: 1)
                HStack(spacing: 2) {
                    ForEach(Section.allCases) { s in
                        SectionTab(section: s, selected: model.section == s) {
                            withAnimation(Motion.standard) { model.section = s }
                        }
                    }
                }
                Spacer(minLength: 20)
                quickSearch
                // SwiftUI's own action: the old showSettingsWindow: selector does nothing on macOS 14 and later.
                IconButton(symbol: "gearshape", label: "Impostazioni") {
                    NSApp.activate()
                    openSettings()
                }
                .onReceive(NotificationCenter.default.publisher(for: .darkroomOpenSettings)) { _ in NSApp.activate(); openSettings() }
                .padding(.leading, 6)
                .padding(.trailing, 10)
            }
        }
        .frame(height: WindowChrome.barHeight)
        .background(Color.window)
    }

    private var quickSearch: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.quiet)
            TextField("", text: $query, prompt: Text("Cerca usato: corpo, obiettivo…").foregroundStyle(Color.quiet))
                .textFieldStyle(.plain)
                .font(.system(size: 12))
                .foregroundStyle(Color.strong)
                .focused($searching)
                .onSubmit {
                    let q = query.trimmingCharacters(in: .whitespaces)
                    guard !q.isEmpty else { return }
                    model.search(q)
                    query = ""
                    searching = false
                }
                .onExitCommand { query = ""; searching = false }
        }
        .padding(.horizontal, 9)
        .frame(width: 250, height: 26)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.well))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(searching ? Color.lineStrong : Color.line, lineWidth: 1))
    }
}

struct SectionTab: View {
    let section: Section
    let selected: Bool
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(section.title)
                .font(.system(size: TypeScale.body, weight: .medium))
                .foregroundStyle(selected || hover ? Color.strong : Color.soft)
                .padding(.horizontal, 10)
                .frame(height: 26)
                .background(RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .fill(Color.white.opacity(selected ? 0.12 : hover ? 0.07 : 0)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help("\(section.title) (⌘\(String(section.key.character)))")
        .onHover { h in withAnimation(Motion.hover) { hover = h } }
    }
}

// MARK: Shared pieces

/// A title, written as given (sentence case), in the interface's own font: no capitals, no letter spacing.
/// `.section` heads a block of a page; `.sidebar` heads a group in a side list (as in Finder) or sits
/// small over a large name.
struct GroupLabel: View {
    enum Style { case section, sidebar }
    let text: String
    var style: Style = .section
    var body: some View {
        switch style {
        case .section:
            Text(text).font(.system(size: TypeScale.panel, weight: .semibold)).foregroundStyle(Color.strong)
        case .sidebar:
            Text(text).font(.system(size: TypeScale.small, weight: .semibold)).foregroundStyle(Color.quiet)
        }
    }
}

/// A number and what it is: the value large and monospaced, the label small under it.
struct Fact: View {
    let value: String
    let label: String
    var size: CGFloat = 17

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.system(size: size, weight: .semibold))
                .monospacedDigit()
                .foregroundStyle(Color.strong)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: TypeScale.small))
                .foregroundStyle(Color.quiet)
                .lineLimit(1)
        }
    }
}

/// Flat row with the 4 % hover fill (Studio Matte §2).
struct HoverRow<Content: View>: View {
    var selected = false
    let action: () -> Void
    @ViewBuilder var content: Content
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            content
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.white.opacity(selected ? 0.12 : hover ? 0.04 : 0))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { h in withAnimation(Motion.hover) { hover = h } }
    }
}

/// A technical value that copies itself with a click (Studio Matte §6).
struct CopyValue: View {
    let text: String
    var size: CGFloat = TypeScale.body
    @State private var copied = false
    @State private var hover = false

    var body: some View {
        Text(copied ? "Copiato" : text)
            .font(.system(size: size))
            .monospacedDigit()
            .foregroundStyle(copied ? Color.soft : Color.strong)
            .textSelection(.enabled)
            .padding(.horizontal, 4)
            .background(RoundedRectangle(cornerRadius: 4).fill(Color.white.opacity(hover ? 0.06 : 0)))
            .onTapGesture {
                copyToPasteboard(text)
                copied = true
                Task { try? await Task.sleep(for: .seconds(0.9)); copied = false }
            }
            .onHover { hover = $0 }
            .help("Clic per copiare")
    }
}

/// Empty state: an SF symbol or only text, `quiet`.
struct EmptyNote: View {
    var symbol: String?
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 22, weight: .light)).foregroundStyle(Color.quiet)
            }
            Text(text).font(.system(size: TypeScale.body)).foregroundStyle(Color.quiet).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Small capsule tag: `raised`, 1 pt edge.
struct Chip: View {
    let text: String
    var active = false
    var body: some View {
        Text(text)
            .font(.system(size: TypeScale.small, weight: .medium))
            .foregroundStyle(active ? Color.strong : Color.soft)
            .padding(.horizontal, 8)
            .frame(height: 20)
            .background(Capsule().fill(active ? Color.white.opacity(0.12) : Color.raised))
            .overlay(Capsule().strokeBorder(Color.line, lineWidth: 1))
    }
}

/// Multi-line text in the matte style: `well`, corners 7, 1 pt edge.
struct MatteTextEditor: View {
    @Binding var text: String
    var placeholder = ""
    var minHeight: CGFloat = 120
    @FocusState private var focused: Bool

    var body: some View {
        ZStack(alignment: .topLeading) {
            TextEditor(text: $text)
                .font(.system(size: TypeScale.body))
                .foregroundStyle(Color.strong)
                .scrollContentBackground(.hidden)
                .scrollIndicators(.never)
                .focused($focused)
                .padding(.horizontal, 5).padding(.vertical, 7)
            if text.isEmpty {
                Text(placeholder)
                    .font(.system(size: TypeScale.body))
                    .foregroundStyle(Color.quiet)
                    .padding(.horizontal, 10).padding(.vertical, 7)
                    .allowsHitTesting(false)
            }
        }
        .frame(minHeight: minHeight)
        .background(RoundedRectangle(cornerRadius: 7, style: .continuous).fill(Color.well))
        .overlay(RoundedRectangle(cornerRadius: 7, style: .continuous).strokeBorder(focused ? Color.lineStrong : Color.line, lineWidth: 1))
    }
}
