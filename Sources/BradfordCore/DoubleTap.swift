import Foundation

/// Recognizes two quick, clean taps of one modifier key.
public struct DoubleTap {
    private var pressedAt: TimeInterval?
    private var lastTap: TimeInterval?
    private let maxHold = 0.35
    private let maxGap = 0.4

    public init() {}

    /// Returns true when this release completes a double tap.
    public mutating func key(down: Bool, at time: TimeInterval) -> Bool {
        if down { pressedAt = time; return false }
        guard let start = pressedAt else { return false }
        pressedAt = nil
        guard time - start <= maxHold else { lastTap = nil; return false }
        if let last = lastTap, start - last <= maxGap { lastTap = nil; return true }
        lastTap = time
        return false
    }

    /// Another key was used, so this is a shortcut and not a tap.
    public mutating func cancel() { pressedAt = nil; lastTap = nil }
}
