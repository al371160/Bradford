import Foundation

/// Splits a 16 kHz mono stream into utterances at pauses.
public struct Segmenter {
    public static let sampleRate = 16_000
    private let frame = 1_600                 // 100 ms
    private let threshold: Float
    private let pauseFrames: Int
    private let maxFrames: Int
    private var pending: [Float] = []
    private var current: [Float] = []
    private var preRoll: [Float] = []
    private var quiet = 0
    private var voiced = 0

    public init(threshold: Float = 0.008, pause: Double = 0.6, maxSeconds: Double = 7) {
        self.threshold = threshold
        pauseFrames = Int(pause * 10)
        maxFrames = Int(maxSeconds * 10)
    }

    public mutating func append(_ samples: [Float]) -> [[Float]] {
        pending += samples
        var done: [[Float]] = []
        while pending.count >= frame {
            let chunk = Array(pending.prefix(frame))
            pending.removeFirst(frame)
            let loud = Audio.rms(chunk) > threshold
            if current.isEmpty {
                if loud { current = preRoll + chunk; voiced = 1; quiet = 0 }
                preRoll = chunk
                continue
            }
            current += chunk
            if loud { voiced += 1; quiet = 0 } else { quiet += 1 }
            if quiet >= pauseFrames || current.count >= maxFrames * frame {
                if let utterance = take() { done.append(utterance) }
            }
        }
        return done
    }

    /// The sentence being spoken right now, once there is enough of it to read.
    public var inProgress: [Float]? { voiced >= 5 ? current : nil }

    /// Ends the utterance in progress, if it holds enough speech.
    public mutating func flush() -> [Float]? {
        current += pending
        pending = []
        return take()
    }

    private mutating func take() -> [Float]? {
        defer { current = []; preRoll = []; quiet = 0; voiced = 0 }
        return voiced >= 3 ? current : nil
    }
}

public enum Audio {
    public static func rms(_ samples: [Float]) -> Float {
        guard !samples.isEmpty else { return 0 }
        return (samples.reduce(0) { $0 + $1 * $1 } / Float(samples.count)).squareRoot()
    }

    /// Rough pitch cue from 0 to 1, based on how often the wave crosses zero.
    public static func brightness(_ samples: [Float]) -> Float {
        guard samples.count > 1 else { return 0 }
        var crossings = 0
        for i in 1..<samples.count where (samples[i] >= 0) != (samples[i - 1] >= 0) { crossings += 1 }
        return min(1, Float(crossings) / Float(samples.count) * 8)
    }
}
