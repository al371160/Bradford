/// Splits a dictation at pauses so it can be transcribed while you are still talking.
/// Every sample lands in exactly one piece, so quiet speech is never thrown away.
public struct PauseCutter {
    private var piece: [Float] = []
    private var quiet = 0
    private var peak: Float = 0
    private var pending: [Float] = []

    public init() {}

    public mutating func append(_ samples: [Float]) -> [[Float]] {
        pending += samples
        var done: [[Float]] = []
        let frame = Segmenter.sampleRate / 10
        while pending.count >= frame {
            let chunk = Array(pending.prefix(frame))
            pending.removeFirst(frame)
            let level = Audio.rms(chunk)
            peak = max(peak, level)
            piece += chunk
            quiet = level < max(0.006, peak * 0.12) ? quiet + 1 : 0
            let seconds = piece.count / Segmenter.sampleRate
            // Cut at a half-second pause, or anyway before the model's 30-second window fills.
            if (quiet >= 5 && seconds >= 2 && peak > 0.006) || seconds >= 25 {
                done.append(piece)
                piece = []
                quiet = 0
                peak = 0
            }
        }
        return done
    }

    /// The audio after the last cut.
    public mutating func rest() -> [Float] {
        defer { piece = []; pending = []; quiet = 0; peak = 0 }
        return piece + pending
    }
}
