import CoreGraphics
import Foundation

/// Places the overlay can rest.
public enum OverlayAnchor: String, CaseIterable, Codable {
    case bottom, bottomLeft, bottomRight, left, right

    public func point(in screen: CGRect) -> CGPoint {
        switch self {
        case .bottom: CGPoint(x: screen.midX, y: screen.minY)
        case .bottomLeft: CGPoint(x: screen.minX, y: screen.minY)
        case .bottomRight: CGPoint(x: screen.maxX, y: screen.minY)
        case .left: CGPoint(x: screen.minX, y: screen.midY)
        case .right: CGPoint(x: screen.maxX, y: screen.midY)
        }
    }

    public static func nearest(to p: CGPoint, in screen: CGRect) -> OverlayAnchor {
        allCases.min { a, b in
            let x = a.point(in: screen), y = b.point(in: screen)
            return hypot(x.x - p.x, x.y - p.y) < hypot(y.x - p.x, y.y - p.y)
        }!
    }
}
