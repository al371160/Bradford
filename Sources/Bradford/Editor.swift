import AppKit
import SwiftUI

/// Formatting actions for whichever note is open.
@MainActor
final class EditorControl: ObservableObject {
    weak var view: NSTextView?

    private func change(_ range: NSRange, _ body: (NSTextStorage) -> Void) {
        guard let view, let storage = view.textStorage, view.shouldChangeText(in: range, replacementString: nil) else { return }
        storage.beginEditing()
        body(storage)
        storage.endEditing()
        view.didChangeText()
    }

    private var line: NSRange {
        guard let view else { return NSRange() }
        return (view.string as NSString).lineRange(for: view.selectedRange())
    }

    func style(size: CGFloat, bold: Bool) {
        let font = bold ? NSFont.boldSystemFont(ofSize: size) : NSFont.systemFont(ofSize: size)
        view?.typingAttributes[.font] = font
        let range = line
        change(range) { $0.addAttribute(.font, value: font, range: range) }
    }

    func toggle(_ trait: NSFontTraitMask) {
        guard let view else { return }
        let manager = NSFontManager.shared
        func flipped(_ font: NSFont) -> NSFont {
            manager.traits(of: font).contains(trait)
                ? manager.convert(font, toNotHaveTrait: trait)
                : manager.convert(font, toHaveTrait: trait)
        }
        let range = view.selectedRange()
        if range.length == 0 {
            let font = view.typingAttributes[.font] as? NSFont ?? .systemFont(ofSize: 15)
            view.typingAttributes[.font] = flipped(font)
            return
        }
        change(range) { storage in
            storage.enumerateAttribute(.font, in: range) { value, part, _ in
                storage.addAttribute(.font, value: flipped(value as? NSFont ?? .systemFont(ofSize: 15)), range: part)
            }
        }
    }

    func highlight() {
        guard let view else { return }
        let range = view.selectedRange().length > 0 ? view.selectedRange() : line
        guard range.length > 0 else { return }
        let marked = view.textStorage?.attribute(.backgroundColor, at: range.location, effectiveRange: nil) != nil
        change(range) {
            if marked { $0.removeAttribute(.backgroundColor, range: range) }
            else { $0.addAttribute(.backgroundColor, value: NSColor.systemYellow.withAlphaComponent(0.4), range: range) }
        }
    }

    /// Cycles the current line: plain, unchecked, checked, plain.
    func checklist() {
        guard let view else { return }
        let range = line
        let text = (view.string as NSString).substring(with: range)
        let head = NSRange(location: range.location, length: text.hasPrefix("☐ ") || text.hasPrefix("☑ ") ? 2 : 0)
        let next = text.hasPrefix("☐ ") ? "☑ " : text.hasPrefix("☑ ") ? "" : "☐ "
        view.insertText(next, replacementRange: head)
    }

    func table() {
        guard let view else { return }
        let table = NSTextTable()
        table.numberOfColumns = 2
        let result = NSMutableAttributedString(string: "\n", attributes: Store.bodyAttributes)
        for row in 0..<2 {
            for column in 0..<2 {
                let block = NSTextTableBlock(table: table, startingRow: row, rowSpan: 1, startingColumn: column, columnSpan: 1)
                block.setBorderColor(.separatorColor)
                block.setWidth(1, type: .absoluteValueType, for: .border)
                block.setWidth(6, type: .absoluteValueType, for: .padding)
                block.setContentWidth(50, type: .percentageValueType)
                let paragraph = NSMutableParagraphStyle()
                paragraph.textBlocks = [block]
                var attributes = Store.bodyAttributes
                attributes[.paragraphStyle] = paragraph
                result.append(NSAttributedString(string: " \n", attributes: attributes))
            }
        }
        result.append(NSAttributedString(string: "\n", attributes: Store.bodyAttributes))
        view.insertText(result, replacementRange: view.selectedRange())
    }
}

struct RichEditor: NSViewRepresentable {
    let note: Note
    let control: EditorControl

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSTextView.scrollableTextView()
        let view = scroll.documentView as! NSTextView
        view.delegate = context.coordinator
        view.isRichText = true
        view.allowsUndo = true
        view.drawsBackground = false
        scroll.drawsBackground = false
        scroll.scrollerStyle = .overlay
        scroll.autohidesScrollers = true
        view.textContainerInset = NSSize(width: 26, height: 20)
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        let view = scroll.documentView as! NSTextView
        control.view = view
        let coordinator = context.coordinator
        guard coordinator.id != note.id || coordinator.revision != note.revision else { return }
        coordinator.id = note.id
        coordinator.revision = note.revision
        coordinator.loading = true
        view.textStorage?.setAttributedString(Store.split(Store.attributed(note)).body)
        // RTF stores fixed colors; keep the text readable in dark mode.
        view.textStorage?.addAttribute(.foregroundColor, value: NSColor.textColor,
                                       range: NSRange(location: 0, length: view.textStorage?.length ?? 0))
        view.typingAttributes = Store.bodyAttributes
        view.undoManager?.removeAllActions()
        coordinator.loading = false
    }

    @MainActor
    final class Coordinator: NSObject, NSTextViewDelegate {
        var id: UUID?
        var revision = -1
        var loading = false

        func textDidChange(_ notification: Notification) {
            guard !loading, let id, let storage = (notification.object as? NSTextView)?.textStorage else { return }
            Store.shared.edit(id, body: storage)
        }
    }
}
