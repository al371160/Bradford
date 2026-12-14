import AVFoundation
import Foundation

/// `Bradford --transcribe file.aiff …` runs the model on audio files and quits.
enum SelfTest {
    static var files: [String] {
        guard let flag = CommandLine.arguments.firstIndex(of: "--transcribe") else { return [] }
        return Array(CommandLine.arguments.dropFirst(flag + 1))
    }

    static func run() async {
        let speech = Speech()
        do {
            var started = Date()
            try await speech.load { _ in }
            print("Model loaded in \(Int(Date().timeIntervalSince(started)))s")
            for path in files {
                let file = try AVAudioFile(forReading: URL(fileURLWithPath: path))
                let format = file.processingFormat
                guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(file.length)),
                      let resampler = Resampler(rate: format.sampleRate) else { continue }
                try file.read(into: buffer)
                let samples = resampler.convert(Array(UnsafeBufferPointer(start: buffer.floatChannelData![0],
                                                                          count: Int(buffer.frameLength))))
                started = Date()
                let result = await speech.transcribe(samples, language: ProcessInfo.processInfo.environment["BRADFORD_LANGUAGE"])
                print(String(format: "%@ [%@] %.1fs: %@", (path as NSString).lastPathComponent,
                             result?.language ?? "-", Date().timeIntervalSince(started), result?.text ?? "(nothing)"))
            }
        } catch {
            print("Failed: \(error)")
            exit(1)
        }
    }
}
