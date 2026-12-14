import AppKit
import BradfordCore
import SwiftUI

private let panelSize = CGSize(width: 520, height: 440)

private final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// A panel that never takes focus from the app being typed in.
final class OverlayPanel: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    static func make(size: CGSize) -> OverlayPanel {
        let panel = OverlayPanel(contentRect: CGRect(origin: .zero, size: size),
                                 styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.hidesOnDeactivate = false
        panel.appearance = NSAppearance(named: .darkAqua)
        return panel
    }
}

@MainActor
final class OverlayController {
    private let panel = OverlayPanel.make(size: panelSize)

    init(state: AppState) {
        let root = OverlayView(move: { [weak self] in self?.follow() }, drop: { [weak self] in self?.drop() })
            .environmentObject(state)
            .environmentObject(state.meter)
        panel.contentView = FirstMouseHostingView(rootView: root)
        place()
        panel.orderFrontRegardless()
        NotificationCenter.default.addObserver(forName: NSApplication.didChangeScreenParametersNotification,
                                               object: nil, queue: .main) { [weak self] _ in MainActor.assumeIsolated { self?.place() } }
    }

    private var screen: CGRect { (panel.screen ?? NSScreen.main)?.visibleFrame ?? .zero }

    private func place() {
        let anchor = AppState.shared.anchor
        let p = anchor.point(in: screen)
        var origin = CGPoint(x: p.x - panelSize.width / 2, y: p.y)
        switch anchor {
        case .bottom: break
        case .bottomLeft: origin.x = p.x
        case .bottomRight: origin.x = p.x - panelSize.width
        case .left: origin = CGPoint(x: p.x, y: p.y - panelSize.height / 2)
        case .right: origin = CGPoint(x: p.x - panelSize.width, y: p.y - panelSize.height / 2)
        }
        panel.setFrameOrigin(origin)
    }

    private func follow() {
        let mouse = NSEvent.mouseLocation
        var origin = CGPoint(x: mouse.x - panelSize.width / 2, y: mouse.y - 30)
        let anchor = AppState.shared.anchor
        if anchor == .bottomLeft { origin.x = mouse.x - 30 }
        if anchor == .bottomRight { origin.x = mouse.x - panelSize.width + 30 }
        if anchor == .left { origin = CGPoint(x: mouse.x - 30, y: mouse.y - panelSize.height / 2) }
        if anchor == .right { origin = CGPoint(x: mouse.x - panelSize.width + 30, y: mouse.y - panelSize.height / 2) }
        panel.setFrameOrigin(origin)
    }

    private func drop() {
        let mouse = NSEvent.mouseLocation
        let target = NSScreen.screens.first { $0.frame.contains(mouse) } ?? NSScreen.main
        AppState.shared.anchor = OverlayAnchor.nearest(to: mouse, in: target?.visibleFrame ?? screen)
        if let target { panel.setFrameOrigin(target.visibleFrame.origin) }
        place()
    }
}
