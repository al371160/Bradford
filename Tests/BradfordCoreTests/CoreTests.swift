import Foundation
import Testing
@testable import BradfordCore

@Test func doubleTapNeedsTwoQuickCleanTaps() {
    var tap = DoubleTap()
    let results = [tap.key(down: true, at: 0), tap.key(down: false, at: 0.1),
                   tap.key(down: true, at: 0.2), tap.key(down: false, at: 0.3)]
    #expect(results == [false, false, false, true])
    _ = tap.key(down: true, at: 5); _ = tap.key(down: false, at: 5.1)
    tap.cancel()
    _ = tap.key(down: true, at: 5.2)
    let cancelled = tap.key(down: false, at: 5.3)
    #expect(!cancelled)
}

@Test func slowTapsDoNotCount() {
    var tap = DoubleTap()
    _ = tap.key(down: true, at: 0); _ = tap.key(down: false, at: 0.1)
    _ = tap.key(down: true, at: 2)
    let second = tap.key(down: false, at: 2.1)
    #expect(!second)
}

@Test func segmenterCutsAtPauseAndIgnoresSilence() {
    var s = Segmenter()
    let silence = [Float](repeating: 0, count: 16_000)
    let speech = (0..<16_000).map { Float(sin(Double($0) * 0.2)) * 0.2 }
    #expect(s.append(silence).isEmpty)
    #expect(s.append(speech).isEmpty)
    #expect(s.append(silence).count == 1)
    #expect(s.flush() == nil)
}

@Test func segmenterCapsLongSpeech() {
    var s = Segmenter(maxSeconds: 2)
    let speech = (0..<80_000).map { Float(sin(Double($0) * 0.2)) * 0.2 }
    #expect(s.append(speech).count == 2)
}

@Test func cleanRemovesMarkers() {
    #expect(Transcript.clean("<|en|> [BLANK_AUDIO] Hello (music)") == "Hello")
    #expect(Transcript.clean("Thank you.") == "")
}

@Test func quizHasThreeChoicesAndCorrectAnswer() {
    let lines = [("uno", "one"), ("dos", "two"), ("tres", "three")].map { SavedLine(original: $0.0, english: $0.1, language: "es") }
    var rng = SystemRandomNumberGenerator()
    let quiz = Quiz.make(from: lines, language: "es", using: &rng)
    #expect(quiz.count == 3)
    for q in quiz {
        #expect(q.choices.count == 3)
        #expect(q.choices[q.answer] == lines.first { $0.original == q.prompt }!.english)
    }
    #expect(Quiz.make(from: Array(lines.prefix(2)), language: "es", using: &rng).isEmpty)
}

@Test func overlaySnapsToNearestAnchor() {
    let screen = CGRect(x: 0, y: 0, width: 1000, height: 800)
    #expect(OverlayAnchor.nearest(to: CGPoint(x: 480, y: 40), in: screen) == .bottom)
    #expect(OverlayAnchor.nearest(to: CGPoint(x: 990, y: 420), in: screen) == .right)
}
