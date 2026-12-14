import SwiftUI

/// White pills flowing right to left, tall in the middle and short at the sides.
struct Waveform: View {
    let levels: [Float]

    var body: some View {
        HStack(spacing: 3) {
            ForEach(levels.indices, id: \.self) { i in
                let before = levels[max(0, i - 1)], after = levels[min(levels.count - 1, i + 1)]
                let smooth = CGFloat(levels[i] * 2 + before + after) / 4
                let envelope = 0.15 + 0.85 * sin(.pi * (Double(i) + 0.5) / Double(levels.count))
                Capsule().fill(.white).frame(width: 3, height: max(3, 36 * envelope * smooth))
            }
        }
        .animation(.linear(duration: 0.1), value: levels)
    }
}

/// The source character and "A" stretched apart, squashing with the volume.
struct StretchGlyphs: View {
    let language: SpokenLanguage
    let level: Float
    let tick: Int
    let large: Bool

    var body: some View {
        HStack {
            glyph(language.glyph, amount: Double(level) * abs(sin(Double(tick) * 0.5)))
            Spacer(minLength: 2)
            glyph("A", amount: Double(level) * abs(cos(Double(tick) * 0.5)))
        }
        .padding(.horizontal, 12)
        .animation(.linear(duration: 0.1), value: tick)
    }

    private func glyph(_ text: String, amount: Double) -> some View {
        Text(text).font(.system(size: large ? 20 : 14, weight: .semibold, design: .rounded))
            .scaleEffect(x: 1 - amount * 0.3, y: 1 + amount * 0.6)
    }
}

/// A pencil drawing a line that follows volume and pitch.
struct Scribble: View {
    let levels: [Float]
    let pitch: [Float]

    var body: some View {
        Canvas { context, size in
            let penRoom: CGFloat = 18
            let step = (size.width - penRoom - 8) / CGFloat(max(1, levels.count - 1))
            var path = Path()
            var tip = CGPoint(x: 4, y: size.height / 2)
            for i in levels.indices {
                let wave = sin(Double(i) * (0.9 + Double(pitch[i]) * 2))
                tip = CGPoint(x: 4 + CGFloat(i) * step,
                              y: size.height * 0.58 + CGFloat(wave) * 12 * CGFloat(levels[i]))
                if i == 0 { path.move(to: tip) } else { path.addLine(to: tip) }
            }
            context.stroke(path, with: .color(.white), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            context.draw(Text(Image(systemName: "pencil")).font(.system(size: 17)).foregroundStyle(.white),
                         at: CGPoint(x: tip.x + 7, y: tip.y - 7))
        }
    }
}
