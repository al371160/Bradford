import SwiftUI

/// Replaces the system scrollbar with just its handle, with no track behind it.
private struct ThinScrollbar: ViewModifier {
    private struct Metrics: Equatable { var offset: CGFloat = 0, content: CGFloat = 0, visible: CGFloat = 0 }
    @State private var metrics = Metrics()
    @State private var position = ScrollPosition()
    /// Where the list was when the handle was grabbed.
    @State private var grabbed: CGFloat?
    @State private var hovering = false

    func body(content: Content) -> some View {
        content
            .scrollIndicators(.never)
            .scrollPosition($position)
            .onScrollGeometryChange(for: Metrics.self) {
                Metrics(offset: $0.contentOffset.y + $0.contentInsets.top, content: $0.contentSize.height,
                        visible: $0.containerSize.height)
            } action: { _, new in metrics = new }
            .overlay(alignment: .topTrailing) { handle }
    }

    @ViewBuilder
    private var handle: some View {
        let hidden = metrics.content - metrics.visible
        if hidden > 1 {
            let height = max(32, metrics.visible * metrics.visible / metrics.content)
            let travel = max(1, metrics.visible - height)
            Capsule()
                .fill(.white.opacity(hovering || grabbed != nil ? 0.42 : 0.22))
                .frame(width: 5, height: height)
                .padding(.horizontal, 3)
                .contentShape(Rectangle())
                .offset(y: travel * min(1, max(0, metrics.offset / hidden)))
                .onHover { hovering = $0 }
                .animation(.fade, value: hovering)
                .gesture(DragGesture(coordinateSpace: .global)
                    .onChanged { drag in
                        let start = grabbed ?? metrics.offset
                        grabbed = start
                        position.scrollTo(y: min(hidden, max(0, start + drag.translation.height * hidden / travel)))
                    }
                    .onEnded { _ in grabbed = nil })
                .accessibilityHidden(true)
        }
    }
}

extension View {
    func thinScrollbar() -> some View { modifier(ThinScrollbar()) }
}
