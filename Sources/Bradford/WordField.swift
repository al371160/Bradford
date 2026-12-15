import BradfordCore
import SwiftUI

/// Words from the current recording, waiting to drift across Home one at a time.
@MainActor
final class WordStream {
    static let shared = WordStream()
    /// True while Home is on screen.
    var watching = false
    private var waiting: [String] = []

    func hear(_ text: String) {
        guard watching else { return }
        waiting = Array((waiting + Words.split(text)).suffix(60))
    }

    func next() -> String? { waiting.isEmpty ? nil : waiting.removeFirst() }
}

/// How far Home has been scrolled. A plain box, so scrolling doesn't rebuild the page.
final class ScrollOffset { var y: CGFloat = 0 }

/// Gray words that appear or fall around the centre column, throbbing in and out of focus.
struct WordField: View {
    /// The width in the middle that stays clear.
    let column: CGFloat
    let scroll: ScrollOffset
    /// Words swell with the volume of what is being recorded.
    let meter: LevelMeter
    @Environment(\.accessibilityReduceMotion) private var still
    @State private var sky = Sky()

    private struct Word {
        let text: String
        let font: Font
        /// Across is a share of the side margin, 0 to 1, so words stay put when the window resizes.
        let left: Bool, across: CGFloat
        let born: Double, life: Double
        let y: CGFloat
        let velocity: CGVector
        /// Near words (the bigger ones) are pushed further by scrolling than far ones.
        let depth: CGFloat
        let scrolled: CGFloat
        let blur: Double, strength: Double, pace: Double, phase: Double
    }

    private final class Sky {
        var words: [Word] = []
        var due = 0.0
        /// Trails the real scroll position, so words glide on and settle.
        var glide: CGFloat = 0
        var swell: CGFloat = 0
        private var last = 0.0

        func follow(_ target: CGFloat, at now: Double) {
            glide += (target - glide) * CGFloat(1 - exp(-min(0.1, now - last) / 0.22))
            last = now
        }

        @MainActor
        func advance(to now: Double, height: CGFloat) {
            words.removeAll { now - $0.born > $0.life }
            guard now >= due, words.count < 46, let text = WordStream.shared.next() else { return }
            due = now + 0.22
            let size = CGFloat.random(in: 13...30)
            let fonts: [Font] = [
                .system(size: size, weight: .medium),
                .custom("SavoyeLetPlain", size: size * 1.6),
                .system(size: size, design: .serif),
            ]
            // Most words start above the page and head downward, each at its own angle; a few wander.
            let fromTop = Double.random(in: 0...1) < 0.75
            let angle = Double.random(in: 0...1) < 0.85 ? Double.random(in: 0.2...0.8) * .pi : .random(in: 0...(2 * .pi))
            let speed = Double.random(in: 14...48)
            words.append(Word(text: text, font: fonts.randomElement()!,
                              left: Bool.random(), across: .random(in: 0...1),
                              born: now, life: .random(in: 8...16),
                              y: fromTop ? -20 : .random(in: 0...height),
                              velocity: CGVector(dx: cos(angle) * speed, dy: sin(angle) * speed),
                              depth: (size - 13) / 17 * 0.9 + 0.2, scrolled: glide,
                              blur: .random(in: 0...2.8), strength: .random(in: 0.3...0.85),
                              pace: .random(in: 0.6...2.2), phase: .random(in: 0...6.28)))
        }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            Canvas { canvas, size in
                let now = context.date.timeIntervalSinceReferenceDate
                sky.follow(scroll.y, at: now)
                sky.swell += (CGFloat(meter.mixed.last ?? 0) - sky.swell) * 0.2
                sky.advance(to: now, height: size.height)
                let margin = max(0, (size.width - column) / 2)
                for word in sky.words {
                    let age = now - word.born
                    let throb = still ? 0 : sin(age * word.pace + word.phase)
                    var layer = canvas
                    layer.opacity = word.strength * (0.7 + 0.3 * throb) * min(1, age / 1.5, (word.life - age) / 2)
                    let blur = max(0, word.blur + 1.6 * throb)
                    if blur > 0.3 { layer.addFilter(.blur(radius: blur)) }
                    let drawn = layer.resolve(Text(word.text).font(word.font).foregroundStyle(Color(white: 0.72)))
                    // Keep the whole word inside its margin where it fits.
                    let width = drawn.measure(in: size).width
                    // Sideways movement bounces between the window edge and the column.
                    let room = max(0, margin - width)
                    var across = word.across * room + (still ? 0 : word.velocity.dx * age)
                    if room > 0 {
                        across = abs(across.truncatingRemainder(dividingBy: 2 * room))
                        if across > room { across = 2 * room - across }
                    } else {
                        across = 0
                    }
                    let inset = width / 2 + across
                    let x = word.left ? inset : size.width - inset
                    let parallax = (sky.glide - word.scrolled) * word.depth
                    layer.translateBy(x: x, y: word.y + (still ? 0 : word.velocity.dy * age - parallax))
                    let scale = still ? 1 : 1 + sky.swell * 0.3 * word.depth
                    layer.scaleBy(x: scale, y: scale)
                    layer.draw(drawn, at: .zero)
                }
            }
        }
        .onAppear { WordStream.shared.watching = true }
        .onDisappear { WordStream.shared.watching = false }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
