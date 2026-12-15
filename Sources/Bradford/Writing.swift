import SwiftUI

/// Reveals its content from left to right, as if being written, each time `value` changes.
private struct Written<Value: Equatable>: ViewModifier {
    let value: Value
    let duration: Double
    @State private var progress: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        content
            .mask(alignment: .leading) {
                GeometryReader { space in
                    // A soft leading edge, like ink still going down.
                    LinearGradient(stops: [.init(color: .black, location: 0.85), .init(color: .clear, location: 1)],
                                   startPoint: .leading, endPoint: .trailing)
                        .frame(width: (space.size.width * 1.2 + 24) * progress)
                        .padding(.vertical, -20)
                }
            }
            .onAppear(perform: write)
            .onChange(of: value) { write() }
    }

    private func write() {
        guard !still else { progress = 1; return }
        var none = Transaction()
        none.disablesAnimations = true
        withTransaction(none) { progress = 0 }
        DispatchQueue.main.async {
            withAnimation(.easeInOut(duration: duration)) { progress = 1 }
        }
    }
}

extension View {
    /// Fades in and settles downward, each entry just after the one above it.
    func cascade(_ index: Int, _ shown: Bool) -> some View {
        opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : -10)
            .animation(.easeOut(duration: 0.4).delay(Double(min(index, 14)) * 0.055), value: shown)
    }

    func written<Value: Equatable>(_ value: Value, duration: Double = 0.8) -> some View {
        modifier(Written(value: value, duration: duration))
    }
}
