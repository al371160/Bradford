import Foundation

public enum Transcript {
    /// Removes the markers and stock phrases Whisper produces for silence or noise.
    public static func clean(_ text: String) -> String {
        let stripped = text
            .replacingOccurrences(of: #"<\|[^|]*\|>|\[[^\]]*\]|\([^)]*\)|（[^）]*）|♪+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"\s{2,}"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        let phantom: Set<String> = ["you", "thank you.", "thanks for watching!", "ご視聴ありがとうございました", "."]
        return phantom.contains(stripped.lowercased()) ? "" : stripped
    }
}
