import SwiftUI

/// The main panel's outline as one line that begins at 12 o'clock and runs clockwise.
private struct ClockwiseOutline: Shape {
    let radius: CGFloat

    func path(in r: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: r.midX, y: r.minY))
        let corners = [CGPoint(x: r.maxX, y: r.minY), CGPoint(x: r.maxX, y: r.maxY),
                       CGPoint(x: r.minX, y: r.maxY), CGPoint(x: r.minX, y: r.minY)]
        for (i, corner) in corners.enumerated() {
            path.addArc(tangent1End: corner, tangent2End: i < 3 ? corners[i + 1] : CGPoint(x: r.midX, y: r.minY), radius: radius)
        }
        path.addLine(to: CGPoint(x: r.midX, y: r.minY))
        return path
    }
}

/// A blue line round the border while something loads. It fades in as it draws itself clockwise from
/// 12 o'clock, then a gradient keeps revolving along it. A known `fraction` draws only that far.
struct LoadingTrace: View {
    let fraction: Double?
    let radius: CGFloat
    @State private var start = Date()
    @State private var shown = false
    @Environment(\.accessibilityReduceMotion) private var still

    private static let light = Color(red: 0.55, green: 0.82, blue: 1)
    private static let colors = Gradient(stops: [
        .init(color: .accentBlue.opacity(0.15), location: 0), .init(color: .accentBlue, location: 0.55),
        .init(color: light, location: 0.85), .init(color: .accentBlue.opacity(0.15), location: 1),
    ])

    var body: some View {
        TimelineView(.animation(paused: still)) { time in
            let elapsed = still ? 0 : time.date.timeIntervalSince(start)
            let drawn = fraction ?? (still ? 1 : ease(min(1, elapsed / 1.4)))
            // Screen angles grow clockwise, and -90 degrees is 12 o'clock.
            let turn = Angle.degrees(-90 + (elapsed / 2.4).truncatingRemainder(dividingBy: 1) * 360)
            ClockwiseOutline(radius: radius - 1)
                .trim(from: 0, to: drawn)
                .stroke(AngularGradient(gradient: Self.colors, center: .center, angle: turn),
                        style: StrokeStyle(lineWidth: 2, lineCap: .round))
                .shadow(color: .accentBlue.opacity(0.6), radius: 4)
                .padding(1)
                .animation(.easeOut(duration: 0.4), value: fraction)
        }
        .opacity(shown ? 1 : 0)
        .onAppear { withAnimation(.easeIn(duration: 0.8)) { shown = true } }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func ease(_ t: Double) -> Double { t * t * (3 - 2 * t) }
}

/// The loading message above the main panel. It fades in, and fades between messages.
struct LoadingCaption: View {
    let text: String
    @State private var shown = false

    var body: some View {
        Text(text).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            .contentTransition(.opacity)
            .animation(.easeInOut(duration: 0.35), value: text)
            .opacity(shown ? 1 : 0)
            .onAppear { withAnimation(.easeIn(duration: 0.7)) { shown = true } }
    }
}
