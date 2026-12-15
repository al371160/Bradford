import AVFoundation
import BradfordCore
import SwiftUI

enum SpokenLanguage: String, CaseIterable, Identifiable {
    case auto, en, es, zh, ja
    var id: String { rawValue }
    var code: String? { self == .auto ? nil : rawValue }
    var name: String {
        switch self {
        case .auto: "Auto"
        case .en: "English"
        case .es: "Spanish"
        case .zh: "Chinese"
        case .ja: "Japanese"
        }
    }
    var glyph: String {
        switch self {
        case .auto: "文"
        case .en: "a"
        case .es: "Ñ"
        case .zh: "中"
        case .ja: "あ"
        }
    }
}

/// Volume history, kept apart so only the overlay redraws many times a second.
@MainActor
final class LevelMeter: ObservableObject {
    @Published var mic = [Float](repeating: 0, count: 23)
    @Published var system = [Float](repeating: 0, count: 23)
    @Published var mixed = [Float](repeating: 0, count: 23)
    @Published var pitch = [Float](repeating: 0, count: 23)
    @Published var tick = 0
    var latestMic: Float = 0, latestSystem: Float = 0, latestPitch: Float = 0
    private var timer: Timer?

    func run(_ on: Bool) {
        guard on != (timer != nil) else { return }
        timer?.invalidate()
        timer = nil
        guard on else { latestMic = 0; latestSystem = 0; return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.step() }
        }
    }

    private func step() {
        func push(_ list: inout [Float], _ value: Float) { list.removeFirst(); list.append(value) }
        // Speech is quiet in raw terms, so scale it up for display.
        let m = min(1, latestMic * 9), s = min(1, latestSystem * 9)
        push(&mic, m); push(&system, s); push(&mixed, max(m, s)); push(&pitch, latestPitch)
        tick += 1
    }
}

@MainActor
final class AppState: ObservableObject {
    static let shared = AppState()

    @Published private(set) var dictating = false
    @Published private(set) var transcribing = false
    @Published private(set) var captionsOn = false
    @Published private(set) var meetingOn = false
    @Published var caption: Caption?
    @Published var message: String?
    @Published var modelStatus = "Loading the speech model…"
    @Published private(set) var modelReady = false

    @Published var language = SpokenLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .auto {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "language") }
    }
    /// Kept apart from `language`, the captions source: forcing Spanish captions must not turn English dictation into Spanish.
    @Published var dictationLanguage = SpokenLanguage(rawValue: UserDefaults.standard.string(forKey: "dictationLanguage")
                                                        ?? String(Locale.preferredLanguages.first?.prefix(2) ?? "")) ?? .auto {
        didSet { UserDefaults.standard.set(dictationLanguage.rawValue, forKey: "dictationLanguage") }
    }
    @Published var textSize = UserDefaults.standard.object(forKey: "textSize") as? Double ?? 22 {
        didSet { UserDefaults.standard.set(textSize, forKey: "textSize") }
    }
    @Published var showOriginal = UserDefaults.standard.object(forKey: "showOriginal") as? Bool ?? true {
        didSet { UserDefaults.standard.set(showOriginal, forKey: "showOriginal") }
    }
    @Published var saveSubtitles = UserDefaults.standard.bool(forKey: "saveSubtitles") {
        didSet { UserDefaults.standard.set(saveSubtitles, forKey: "saveSubtitles") }
    }
    var anchor = OverlayAnchor(rawValue: UserDefaults.standard.string(forKey: "anchor") ?? "") ?? .bottom {
        willSet { objectWillChange.send() }
        didSet { UserDefaults.standard.set(anchor.rawValue, forKey: "anchor") }
    }

    let meter = LevelMeter()
    let translator = Translator()
    private let speech = Speech()
    private let mic = MicCapture()
    private let systemAudio = SystemAudioCapture()
    private var micRunning = false
    private var systemRunning = false
    private var micSegments = Segmenter()
    private var systemSegments = Segmenter()
    /// Phrases of the current dictation, transcribed while you are still talking.
    private var cutter = PauseCutter()
    private var pieces: [Task<String?, Never>] = []
    private var meetingNote: UUID?
    private var subtitleNote: UUID?
    private var captionClear: Task<Void, Never>?
    private var drafting = false
    private var lastDraft = Date.distantPast
    /// Counts finished sentences, so a late draft never replaces its final caption.
    private var sentence = 0
    private var systemSignalSeen = false
    /// Set when captions were started as a transcript, which is saved in any language.
    private var recording = false

    func prepareModel() {
        modelStatus = "Loading the speech model…"
        Task {
            do {
                try await speech.load { fraction in
                    Task { @MainActor in
                        let state = AppState.shared
                        guard !state.modelReady else { return }
                        state.modelStatus = fraction < 1 ? "Downloading the speech model: \(Int(fraction * 100))%"
                                                         : "Preparing the model (the first time takes a few minutes)…"
                    }
                }
                modelReady = true
                modelStatus = "Ready"
                NSLog("Bradford: speech model ready")
            } catch {
                modelStatus = "The speech model could not load: \(error.localizedDescription)"
                NSLog("Bradford: model load failed: \(error)")
            }
        }
    }

    func toggleDictation() {
        if dictating { finishDictation(); return }
        guard ready(), !transcribing else { return }
        cutter = PauseCutter()
        pieces = []
        dictating = true
        syncCapture()
    }

    func toggleCaptions(record: Bool = false) {
        if captionsOn {
            captionsOn = false
            caption = nil
        } else {
            guard ready() else { return }
            captionsOn = true
            subtitleNote = nil
            recording = record
            systemSignalSeen = false
            warnIfSilent()
        }
        syncCapture()
    }

    func toggleMeeting() {
        if meetingOn {
            meetingOn = false
            if let rest = micSegments.flush() { meetingLine(rest, speaker: "You") }
            if let rest = systemSegments.flush() { meetingLine(rest, speaker: "Others") }
            meetingNote = nil
            captionsOn = false
            caption = nil
        } else {
            guard ready() else { return }
            let title = "Meeting " + Date().formatted(date: .abbreviated, time: .shortened)
            meetingNote = Store.shared.add(.meeting, title: title)
            micSegments = Segmenter()
            meetingOn = true
            if !captionsOn { toggleCaptions() }
        }
        syncCapture()
    }

    private func ready() -> Bool {
        if !modelReady { flash(modelStatus) }
        return modelReady
    }

    func flash(_ text: String) {
        message = text
        Task {
            try? await Task.sleep(for: .seconds(5))
            if message == text { message = nil }
        }
    }

    /// Starts and stops the microphone and system tap to match the active modes.
    private func syncCapture() {
        let needMic = dictating || meetingOn
        let needSystem = captionsOn || meetingOn

        if needMic && !micRunning {
            micRunning = true
            Task {
                guard await AVCaptureDevice.requestAccess(for: .audio) else {
                    self.fail("Allow the microphone in System Settings > Privacy & Security.")
                    return
                }
                guard self.dictating || self.meetingOn else { self.micRunning = false; return }
                do {
                    try self.mic.start { samples in
                        DispatchQueue.main.async { MainActor.assumeIsolated { self.heardMic(samples) } }
                    }
                } catch { self.fail(error.localizedDescription) }
            }
        } else if !needMic && micRunning {
            mic.stop()
            micRunning = false
            meter.latestMic = 0
        }

        if needSystem && !systemRunning {
            do {
                systemSegments = Segmenter(pause: 0.4, maxSeconds: 6)
                try systemAudio.start { samples in
                    DispatchQueue.main.async { MainActor.assumeIsolated { self.heardSystem(samples) } }
                }
                systemRunning = true
            } catch {
                captionsOn = false
                flash(error.localizedDescription)
            }
        } else if !needSystem && systemRunning {
            systemAudio.stop()
            systemRunning = false
            meter.latestSystem = 0
        }
        meter.run(dictating || captionsOn || meetingOn)
    }

    private func fail(_ text: String) {
        mic.stop()
        micRunning = false
        dictating = false
        if meetingOn { toggleMeeting() }
        syncCapture()
        flash(text)
    }

    private func heardMic(_ samples: [Float]) {
        meter.latestMic = Audio.rms(samples)
        meter.latestPitch = Audio.brightness(samples)
        if dictating { cutter.append(samples).forEach(transcribePiece) }
        if meetingOn { for utterance in micSegments.append(samples) { meetingLine(utterance, speaker: "You") } }
    }

    private func heardSystem(_ samples: [Float]) {
        let level = Audio.rms(samples)
        meter.latestSystem = level
        if level > 0 { systemSignalSeen = true }
        for utterance in systemSegments.append(samples) {
            if captionsOn { subtitle(utterance) }
            else if meetingOn { meetingLine(utterance, speaker: "Others") }
        }
        draft()
    }

    private func draft() {
        guard captionsOn, !drafting, Date().timeIntervalSince(lastDraft) > 0.2,
              let audio = systemSegments.inProgress else { return }
        drafting = true
        let now = sentence
        Task {
            defer { drafting = false; lastDraft = Date() }
            guard let heard = await speech.transcribe(audio, language: language.code, draft: true) else { return }
            let translated = await english(heard.text, from: heard.language)
            if captionsOn, sentence == now { show(Caption(original: heard.text, english: translated ?? heard.text)) }
        }
    }

    private func warnIfSilent() {
        Task {
            try? await Task.sleep(for: .seconds(8))
            if captionsOn && !systemSignalSeen {
                flash("No system audio yet. Play something, and check System Audio Recording in Privacy settings.")
            }
        }
    }

    private func transcribePiece(_ audio: [Float]) {
        let language = dictationLanguage.code
        pieces.append(Task {
            guard let heard = await speech.transcribe(audio, language: language) else { return nil }
            WordStream.shared.hear(heard.text)
            return heard.text
        })
    }

    private func finishDictation() {
        dictating = false
        syncCapture()
        // Only the words since the last pause are still left to transcribe.
        transcribePiece(cutter.rest())
        let waiting = pieces
        pieces = []
        transcribing = true
        Task {
            defer { transcribing = false }
            var heard: [String] = []
            for piece in waiting {
                if let text = await piece.value { heard.append(text) }
            }
            let text = Cleanup.dictation(heard.joined(separator: " "))
            guard !text.isEmpty else {
                flash("No speech was heard.")
                return
            }
            // With Bradford in front and no text field focused there is nowhere to paste; the note is still saved.
            let nowhere = NSApp.isActive && !(NSApp.keyWindow?.firstResponder is NSText)
            if !nowhere && !Paster.paste(text) { flash("Copied. Allow Accessibility so Bradford can paste for you.") }
            let note = Store.shared.add(.dictation, title: String(text.prefix(40)))
            Store.shared.append(text, to: note)
        }
    }

    private func english(_ text: String, from language: String) async -> String? {
        language == "en" ? text : await translator.translate(text, from: language)
    }

    private func subtitle(_ audio: [Float]) {
        // Captured now: the meeting may have ended by the time the text is ready.
        let meeting = meetingNote
        sentence += 1
        Task {
            guard let heard = await speech.transcribe(audio, language: language.code) else { return }
            WordStream.shared.hear(heard.text)
            let translated = await english(heard.text, from: heard.language)
            let text = translated ?? heard.text
            if translated == nil { flash("Translation is unavailable for this language. Showing the original.") }
            if let meeting { Store.shared.append("Others: \(text)", to: meeting) }
            guard captionsOn else { return }
            show(Caption(original: heard.text, english: text))
            let learn = saveSubtitles && translated != nil && heard.language != "en"
            if recording || learn {
                if subtitleNote == nil || !Store.shared.notes.contains(where: { $0.id == subtitleNote }) {
                    subtitleNote = Store.shared.add(.subtitles, title: "Subtitles " + Date().formatted(date: .abbreviated, time: .shortened))
                }
                Store.shared.append(heard.language == "en" || translated == nil ? heard.text : "\(heard.text)\n\(text)", to: subtitleNote!)
                if learn {
                    var line = SavedLine(original: heard.text, english: text, language: heard.language)
                    line.note = subtitleNote
                    Store.shared.save(line)
                }
            }
        }
    }

    private func show(_ new: Caption) {
        caption = new
        captionClear?.cancel()
        captionClear = Task {
            try? await Task.sleep(for: .seconds(8))
            if !Task.isCancelled { caption = nil }
        }
    }

    private func meetingLine(_ audio: [Float], speaker: String) {
        guard let note = meetingNote else { return }
        // "You" speaks the dictation language; "Others" come from the Mac's audio.
        let source = speaker == "You" ? dictationLanguage : language
        Task {
            guard let heard = await speech.transcribe(audio, language: source.code) else { return }
            WordStream.shared.hear(heard.text)
            Store.shared.append("\(speaker): \(heard.text)", to: note)
        }
    }
}
