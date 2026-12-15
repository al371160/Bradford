import Foundation

public struct SavedLine: Codable, Hashable, Identifiable {
    public var id = UUID()
    public var original: String
    public var english: String
    public var language: String
    public var date = Date()
    /// The saved subtitle section it came from. Missing on lines saved by earlier builds.
    public var note: UUID?

    public init(original: String, english: String, language: String) {
        self.original = original
        self.english = english
        self.language = language
    }
}

public struct Question: Equatable {
    public let prompt: String
    public let choices: [String]
    public let answer: Int
}

public enum Quiz {
    /// Lines whose section still exists. Older lines are matched by their text.
    public static func surviving(_ lines: [SavedLine], notes: [(id: UUID, text: String)]) -> [SavedLine] {
        let ids = Set(notes.map(\.id))
        return lines.filter { line in
            if let note = line.note { return ids.contains(note) }
            return notes.contains { $0.text.contains(line.original) }
        }
    }

    /// "What does this line mean?" questions, with other saved translations as wrong answers.
    public static func make<R: RandomNumberGenerator>(from lines: [SavedLine], language: String, using rng: inout R) -> [Question] {
        let pool = Array(Set(lines.map(\.english))).sorted()
        var seen = Set<String>()
        return lines.filter { $0.language == language && seen.insert($0.original).inserted }
            .compactMap { line in
                let wrong = pool.filter { $0 != line.english }.shuffled(using: &rng).prefix(2)
                guard wrong.count == 2 else { return nil }
                let choices = (Array(wrong) + [line.english]).shuffled(using: &rng)
                return Question(prompt: line.original, choices: choices, answer: choices.firstIndex(of: line.english)!)
            }
            .shuffled(using: &rng)
    }
}
