import SwiftUI

/// The alto-clef "B": two curls whose tips and middle point share one left edge.
struct ClefB: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        let scale = rect.height / 22
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: (x - 1.5) * scale, y: (y - 7) * scale) }
        func curve(_ a: CGFloat, _ b: CGFloat, _ c: CGFloat, _ d: CGFloat, _ x: CGFloat, _ y: CGFloat) {
            p.addCurve(to: pt(x, y), control1: pt(a, b), control2: pt(c, d))
        }
        p.move(to: pt(2, 18))
        curve(6, 16.5, 8, 14.5, 8.8, 12)
        curve(10, 14.5, 12, 15.6, 14.5, 15.4)
        curve(17, 15.2, 18.2, 13.8, 18.2, 11.8)
        curve(18.2, 9.8, 16, 9, 13, 9)
        curve(10, 9, 7.5, 9.8, 5.5, 11.8)
        p.addLine(to: pt(3.5, 8.5))
        curve(6, 7.4, 9.5, 7, 14, 7)
        curve(19.5, 7, 23.5, 8.8, 23.5, 12.3)
        curve(23.5, 16, 20, 17.6, 16, 17.6)
        curve(13.5, 17.6, 11.8, 16.8, 10.8, 16)
        curve(10, 16.8, 9, 17.5, 8, 18)
        curve(9, 18.5, 10, 19.2, 10.8, 20)
        curve(11.8, 19.2, 13.5, 18.4, 16, 18.4)
        curve(20, 18.4, 23.5, 20, 23.5, 23.7)
        curve(23.5, 27.2, 19.5, 29, 14, 29)
        curve(9.5, 29, 6, 28.6, 3.5, 27.5)
        p.addLine(to: pt(5.5, 24.2))
        curve(7.5, 26.2, 10, 27, 13, 27)
        curve(16, 27, 18.2, 26.2, 18.2, 24.2)
        curve(18.2, 22.2, 17, 20.8, 14.5, 20.6)
        curve(12, 20.4, 10, 21.5, 8.8, 24)
        curve(8, 21.5, 6, 19.5, 2, 18)
        p.closeSubpath()
        for y in [10.0, 26.0] {
            let c = pt(4.7, y)
            p.addEllipse(in: CGRect(x: c.x - 2.7 * scale, y: c.y - 2.7 * scale, width: 5.4 * scale, height: 5.4 * scale))
        }
        return p
    }
}

struct Logo: View {
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 2) {
            ClefB().fill(.white).frame(width: 19, height: 19)
                .alignmentGuide(.firstTextBaseline) { $0[.bottom] }
            Text("radford").font(.system(size: 25, weight: .bold, design: .rounded))
        }
        .accessibilityElement()
        .accessibilityLabel("Bradford")
    }
}
