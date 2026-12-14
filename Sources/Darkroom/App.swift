import AppKit
import DarkroomCore
import SwiftUI

@main
struct DarkroomApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @ObservedObject private var model = AppModel.shared

    var body: some Scene {
        Window("Darkroom", id: "main") {
            RootView()
                .scrollIndicators(.never)
                // Studio Matte: always dark, never the system blue, no focus ring.
                .preferredColorScheme(.dark)
                .tint(.white)
                .focusEffectDisabled()
        }
        .defaultSize(width: 1320, height: 880)
        .windowStyle(.hiddenTitleBar)
        .commands {
            CommandGroup(replacing: .newItem) {
                Menu("Nuovo nell'archivio") {
                    ForEach(EntryKind.allCases, id: \.self) { k in
                        Button(k.singular) { model.newEntry(k) }
                    }
                }
                Button("Aggiungi attrezzatura…") { model.section = .gear; model.showAddGear = true }
                    .keyboardShortcut("n", modifiers: [.command, .shift])
            }
            CommandMenu("Vai") {
                ForEach(Section.allCases) { s in
                    Button(s.title) { model.section = s }.keyboardShortcut(s.key, modifiers: .command)
                }
                Divider()
                Button("Cerca nel mercato") { model.section = .market; MarketModel.shared.focusSearch = true }
                    .keyboardShortcut("f", modifiers: [.command, .shift])
                Button("Inizio del mercato") { model.section = .market; MarketModel.shared.close() }
                    .keyboardShortcut("[", modifiers: .command)
            }
            CommandGroup(replacing: .help) {}
        }

        Settings {
            SettingsView()
                .preferredColorScheme(.dark)
                .tint(.white)
                .focusEffectDisabled()
        }
    }
}

extension Notification.Name {
    /// Opens the settings window (the top bar holds SwiftUI's openSettings action).
    static let darkroomOpenSettings = Notification.Name("DarkroomOpenSettings")
}

/// A click outside a text field ends its editing, as people expect: no caret left blinking in a
/// search box. Done on mouse up, after the click has reached its target, so a click on a row of
/// a field's suggestion list still lands before the list goes away.
@MainActor
enum ClickAway {
    private static var outside = false
    static func install() {
        NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { e in
            guard let w = e.window, let editor = w.firstResponder as? NSTextView, editor.isFieldEditor else {
                outside = false
                return e
            }
            if e.type == .leftMouseDown {
                let hit = w.contentView?.hitTest(e.locationInWindow)
                var v = hit
                var inField = false
                while let x = v { if x is NSTextField || x is NSTextView { inField = true; break }; v = x.superview }
                outside = !inField
            } else if outside {
                outside = false
                DispatchQueue.main.async {
                    if w.firstResponder === editor { w.makeFirstResponder(nil) }
                }
            }
            return e
        }
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        MainActor.assumeIsolated {
            NSApp.appearance = NSAppearance(named: .darkAqua)
            ClickAway.install()
            Snapshots.startIfRequested()
            DevHooks.start()
        }
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { true }

    func applicationWillTerminate(_ notification: Notification) {
        MainActor.assumeIsolated { AppModel.shared.saveNow() }
    }
}

/// Development aid (with DARKROOM_SNAPSHOT): DARKROOM_SECTION=home|gear|archive|market opens a
/// section, DARKROOM_SEARCH=<query> runs a market search, DARKROOM_ADD=1 opens the gear picker.
@MainActor
enum DevHooks {
    static func start() {
        let env = ProcessInfo.processInfo.environment
        guard env["DARKROOM_SNAPSHOT"] != nil else { return }
        if let s = env["DARKROOM_SECTION"].flatMap(Section.init(rawValue:)) { AppModel.shared.section = s }
        if let q = env["DARKROOM_SEARCH"] { AppModel.shared.search(q) }
        if let t = env["DARKROOM_TYPE"] {
            // Types into the market's search box without running it (completion and list).
            AppModel.shared.section = .market
            Task {
                try? await Task.sleep(for: .seconds(2))
                // Launched from a script the app is in the background: no key window, no focus.
                NSApp.activate(ignoringOtherApps: true)
                MarketModel.shared.focusSearch = true
                try? await Task.sleep(for: .milliseconds(300))
                MarketModel.shared.query = t
            }
        }
        if env["DARKROOM_ADD"] == "1" { AppModel.shared.showAddGear = true }
        if let i = env["DARKROOM_ENTRY"].flatMap(Int.init), AppModel.shared.library.entries.indices.contains(i) {
            AppModel.shared.selectedEntry = AppModel.shared.library.entries[i].id
        }
        if env["DARKROOM_HEIGHT"] != nil || env["DARKROOM_WIDTH"] != nil {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                if let w = NSApp.windows.first(where: { $0.isVisible }) {
                    let h = env["DARKROOM_HEIGHT"].flatMap(Double.init) ?? w.frame.height
                    let wd = env["DARKROOM_WIDTH"].flatMap(Double.init) ?? w.frame.width
                    w.setFrame(NSRect(x: w.frame.minX, y: w.frame.maxY - h, width: wd, height: h), display: true)
                }
            }
        }
        // DARKROOM_SCROLL=<points>: scrolls the largest scroll view down, to capture what is below the fold.
        if let y = env["DARKROOM_SCROLL"].flatMap(Double.init) {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                @MainActor func all(_ v: NSView) -> [NSScrollView] {
                    var found = v.subviews.flatMap(all)
                    if let s = v as? NSScrollView { found.append(s) }
                    return found
                }
                guard let root = NSApp.windows.first(where: { $0.isVisible })?.contentView,
                      let sv = all(root).max(by: { $0.frame.width * $0.frame.height < $1.frame.width * $1.frame.height }),
                      let doc = sv.documentView else { return }
                let room = max(0, doc.frame.height - sv.contentView.bounds.height)
                sv.contentView.scroll(to: NSPoint(x: 0, y: doc.isFlipped ? min(y, room) : max(0, room - y)))
                sv.reflectScrolledClipView(sv.contentView)
            }
        }
        if env["DARKROOM_SETTINGS"] == "1" {
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(1))
                NotificationCenter.default.post(name: .darkroomOpenSettings, object: nil)
            }
        }
        if let i = env["DARKROOM_GEAR"].flatMap(Int.init), AppModel.shared.library.gear.indices.contains(i) {
            AppModel.shared.selectedGear = AppModel.shared.library.gear[i].id
        }
    }
}
