import AppKit
import BradfordCore

/// Double-tap left Control to dictate, double-tap right Command for captions.
final class Hotkeys {
    private var control = DoubleTap()
    private var command = DoubleTap()
    private var monitors: [Any] = []
    private let dictate: () -> Void
    private let captions: () -> Void

    init(dictate: @escaping () -> Void, captions: @escaping () -> Void) {
        self.dictate = dictate
        self.captions = captions
        // Watching keys in other apps and pasting into them both need Accessibility access.
        let prompt = kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String
        _ = AXIsProcessTrustedWithOptions([prompt: true] as CFDictionary)
        install()
    }

    private func install() {
        let mask: NSEvent.EventTypeMask = [.flagsChanged, .keyDown, .leftMouseDown]
        if let global = NSEvent.addGlobalMonitorForEvents(matching: mask, handler: { [weak self] in self?.handle($0) }) {
            monitors.append(global)
        }
        if let local = NSEvent.addLocalMonitorForEvents(matching: mask, handler: { [weak self] in self?.handle($0); return $0 }) {
            monitors.append(local)
        }
    }

    private func handle(_ event: NSEvent) {
        guard event.type == .flagsChanged else { control.cancel(); command.cancel(); return }
        let flags = event.modifierFlags.rawValue
        switch event.keyCode {
        case 59: // left Control
            command.cancel()
            if control.key(down: flags & 0x01 != 0, at: event.timestamp) { dictate() }
        case 54: // right Command
            control.cancel()
            if command.key(down: flags & 0x10 != 0, at: event.timestamp) { captions() }
        default:
            control.cancel(); command.cancel()
        }
    }
}
