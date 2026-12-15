import Foundation

/// Tidies dictation: drops hesitations and stutters and applies spoken corrections.
/// Deliberately cautious, because removing words you meant is worse than leaving an "um".
public enum Cleanup {
    public static func dictation(_ text: String) -> String {
        var result = text
        func replace(_ pattern: String, _ with: String) {
            result = result.replacingOccurrences(of: pattern, with: with, options: [.regularExpression, .caseInsensitive])
        }
        // "Scratch that" throws away the sentence or clause before it.
        replace(#"[^.?!。？！\n]*[,.?!]?\s*\b(scratch|strike|delete) that\b[,.!]?\s*"#, " ")
        // Hesitations.
        replace(#"(?<![\p{L}'-])(um+|uh+|uhm+|erm+|er|hmm+|mm+)(?![\p{L}'-])[,.]?\s*"#, "")
        replace(#"(呃|嗯|えーと|えっと)[、，,]?"#, "")
        // Stutters: "th- the", "I, I, I", "I want I want".
        replace(#"\b(\p{L}{1,3})-[,\s]*(?=\1)"#, "")
        replace(#"\b(?!(?:had|that|very|really|no|so|bye|ha)\b)([\p{L}']+)(?:[,\s]+\1\b)+"#, "$1")
        replace(#"\b([\p{L}']+(?:\s+[\p{L}']+){1,3}),?\s+\1\b"#, "$1")
        result = corrected(result)

        replace(#"\s+([,.?!])"#, "$1")
        replace(#",(\s*,)+"#, ",")
        replace(#"[ \t]{2,}"#, " ")
        replace(#"^[\s,]+|\s+$"#, "")
        guard let first = result.first else { return result }
        return first.uppercased() + result.dropFirst()
    }

    /// "at three, no wait, four" becomes "at four".
    private static func corrected(_ text: String) -> String {
        let cue = #"\s*[,;—–-]\s*(?:no,? wait|wait,? no|i mean|or rather|make that)\b[,:]?\s*"#
        var result = text
        var searchFrom = result.startIndex
        while let found = result.range(of: cue, options: [.regularExpression, .caseInsensitive], range: searchFrom..<result.endIndex) {
            var before = result[..<found.lowerBound].split(separator: " ").map(String.init)
            let after = result[found.upperBound...]
            let end = after.firstIndex { ",.?!".contains($0) } ?? after.endIndex
            let fix = after[..<end].split(separator: " ").map(String.init)
            func bare(_ word: String) -> String { word.lowercased().trimmingCharacters(in: .punctuationCharacters) }
            // Restart from a repeated word if there is one, otherwise swap a short fix for as many words.
            if let first = fix.first, let again = before.suffix(8).lastIndex(where: { bare($0) == bare(first) }) {
                before.removeSubrange(again...)
            } else if (1...2).contains(fix.count), before.count >= fix.count {
                before.removeLast(fix.count)
            } else {
                searchFrom = found.upperBound
                continue
            }
            let head = before.joined(separator: " ")
            result = head + (head.isEmpty ? "" : " ") + String(after)
            searchFrom = result.startIndex
        }
        return result
    }
}
