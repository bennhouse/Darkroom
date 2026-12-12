import AppKit
import SwiftUI

/// The market's search box. An AppKit field, so Tab, →, ↑ ↓ and Esc reach us before the field
/// editor takes them (SwiftUI's key handlers do not see them in a focused text field on macOS).
/// `completion` is the rest of the suggested name, drawn in grey after the typed text.
struct CompletingField: NSViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    var placeholder: String
    var completion: String?
    var onAccept: () -> Void
    var onSubmit: () -> Void
    var onMove: (Int) -> Void
    var onCancel: () -> Void

    static let font = NSFont.systemFont(ofSize: 18)

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> FocusField {
        let f = FocusField()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = Self.font
        f.textColor = NSColor(white: 0.94, alpha: 1)
        f.placeholderAttributedString = NSAttributedString(string: placeholder, attributes: [
            .foregroundColor: NSColor(white: 0.44, alpha: 1), .font: Self.font,
        ])
        f.cell?.usesSingleLineMode = true
        f.cell?.lineBreakMode = .byClipping
        f.cell?.isScrollable = true
        f.delegate = context.coordinator
        f.onFocus = { [weak coordinator = context.coordinator] in coordinator?.parent.focused = true }
        return f
    }

    func updateNSView(_ f: FocusField, context: Context) {
        context.coordinator.parent = self
        if f.stringValue != text {
            f.stringValue = text
            // Put the caret at the end after a programmatic change (accepted completion).
            if let editor = f.currentEditor() { editor.selectedRange = NSRange(location: (text as NSString).length, length: 0) }
        }
        if focused, f.window != nil, f.currentEditor() == nil {
            DispatchQueue.main.async { f.window?.makeFirstResponder(f) }
        } else if !focused, f.currentEditor() != nil {
            // Esc or a click elsewhere: really leave the field, so the caret stops blinking.
            DispatchQueue.main.async { if f.currentEditor() != nil { f.window?.makeFirstResponder(nil) } }
        }
    }

    final class FocusField: NSTextField {
        var onFocus: (() -> Void)?
        override func becomeFirstResponder() -> Bool {
            let ok = super.becomeFirstResponder()
            // Studio Matte: a white caret, not the system accent.
            (currentEditor() as? NSTextView)?.insertionPointColor = NSColor(white: 0.94, alpha: 1)
            if ok { onFocus?() }
            return ok
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: CompletingField
        init(_ parent: CompletingField) { self.parent = parent }

        func controlTextDidChange(_ note: Notification) {
            guard let f = note.object as? NSTextField else { return }
            parent.text = f.stringValue
        }

        func controlTextDidEndEditing(_ note: Notification) {
            parent.focused = false
        }

        func control(_ control: NSControl, textView: NSTextView, doCommandBy sel: Selector) -> Bool {
            switch sel {
            case #selector(NSResponder.insertTab(_:)):
                guard parent.completion != nil else { return false }
                parent.onAccept()
                return true
            case #selector(NSResponder.moveRight(_:)), #selector(NSResponder.moveToEndOfLine(_:)):
                let atEnd = textView.selectedRange().location >= (textView.string as NSString).length
                guard parent.completion != nil, atEnd else { return false }
                parent.onAccept()
                return true
            case #selector(NSResponder.insertNewline(_:)):
                parent.onSubmit()
                return true
            case #selector(NSResponder.moveUp(_:)):
                parent.onMove(-1)
                return true
            case #selector(NSResponder.moveDown(_:)):
                parent.onMove(1)
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}
