import BradfordCore
import Foundation
import WhisperKit

/// One Whisper model, used by one request at a time.
actor Speech {
    static let variant = "large-v3-v20240930_626MB"
    private var kit: WhisperKit?
    private var last: Task<Void, Never>?

    func load(progress: @escaping @Sendable (Double) -> Void) async throws {
        let base = Store.folder.appendingPathComponent("models")
        let folder = try await WhisperKit.download(variant: Self.variant, downloadBase: base) { progress($0.fractionCompleted) }
        progress(1)
        kit = try await WhisperKit(WhisperKitConfig(downloadBase: base, modelFolder: folder.path, verbose: false,
                                                    logLevel: .error, load: true, download: false))
        // The first request is much slower than the rest, so spend it on silence now.
        _ = await run([Float](repeating: 0, count: Segmenter.sampleRate), language: "en", draft: true)
    }

    /// Returns the cleaned text and the language code, or nil when nothing was said.
    func transcribe(_ audio: [Float], language: String?, draft: Bool = false) async -> (text: String, language: String)? {
        let earlier = last
        let task = Task { () -> (text: String, language: String)? in
            _ = await earlier?.value
            return await self.run(audio, language: language, draft: draft)
        }
        last = Task { _ = await task.value }
        return await task.value
    }

    private func run(_ audio: [Float], language: String?, draft: Bool) async -> (text: String, language: String)? {
        guard let kit, audio.count > Segmenter.sampleRate / 4 else { return nil }
        // Whisper wants at least a second of audio.
        let padded = audio + [Float](repeating: 0, count: max(0, Segmenter.sampleRate * 5 / 4 - audio.count))
        var options = DecodingOptions(task: .transcribe, language: language, detectLanguage: language == nil,
                                      skipSpecialTokens: true, withoutTimestamps: true)
        // A draft is replaced within a second, so never pay for retries on it.
        if draft {
            options.temperatureFallbackCount = 0
            options.firstTokenLogProbThreshold = nil
        }
        do {
            let results: [TranscriptionResult] = try await kit.transcribe(audioArray: padded, decodeOptions: options)
            let text = Transcript.clean(results.map(\.text).joined(separator: " "))
            guard !text.isEmpty else { return nil }
            return (text, language ?? results.first?.language ?? "en")
        } catch {
            NSLog("Bradford: transcription failed: \(error)")
            return nil
        }
    }
}
