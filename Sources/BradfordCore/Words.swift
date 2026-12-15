import Foundation
import NaturalLanguage

public enum Words {
    /// Splits heard text into single words, including Chinese and Japanese, without speaker labels.
    public static func split(_ text: String) -> [String] {
        let spoken = text.replacingOccurrences(of: "(?m)^(You|Others): ", with: "", options: .regularExpression)
        let tokens = NLTokenizer(unit: .word)
        tokens.string = spoken
        return tokens.tokens(for: spoken.startIndex..<spoken.endIndex).map { String(spoken[$0]) }
    }
}
