import SwiftUI

/// Finding words in one recording: the same matching as the search on
/// Days, but every place it was said, and where in the paragraph.
enum TranscriptFind {
    struct Match: Equatable {
        /// The paragraph's id, and when it starts.
        let paragraph: Int
        let start: Double
        /// In the paragraph's text, in UTF-16.
        let range: NSRange
    }

    /// What was typed, ready to look for. Nil when it's too little: one
    /// letter is in nearly every word, while one Chinese character says
    /// something.
    static func needle(_ typed: String) -> String? {
        let text = typed.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = text.unicodeScalars.first else { return nil }
        return text.count > 1 || first.value >= 0x2E80 ? text : nil
    }

    static func matches(_ typed: String, in paragraphs: [(id: Int, start: Double, text: String)]) -> [Match] {
        guard let needle = needle(typed) else { return [] }
        var found: [Match] = []
        for p in paragraphs {
            let text = p.text as NSString
            var from = 0
            while from < text.length {
                let hit = text.range(of: needle, options: [.caseInsensitive, .diacriticInsensitive],
                                     range: NSRange(location: from, length: text.length - from))
                guard hit.location != NSNotFound, hit.length > 0 else { break }
                found.append(Match(paragraph: p.id, start: p.start, range: hit))
                from = NSMaxRange(hit)
            }
        }
        return found
    }

    /// The match to show first: the one shown before if it's still there,
    /// else the first from where you were reading, round to the top.
    static func first(in matches: [Match], keeping old: Match?, from start: Double) -> Int? {
        guard !matches.isEmpty else { return nil }
        if let old, let same = matches.firstIndex(where: { $0.paragraph == old.paragraph && $0.range.location == old.range.location }) {
            return same
        }
        return matches.firstIndex { $0.start >= (old?.start ?? start) } ?? 0
    }

    /// The next (or the one before), round from the end to the start.
    static func step(_ index: Int?, by step: Int, of count: Int) -> Int? {
        guard count > 0 else { return nil }
        guard let index else { return step > 0 ? 0 : count - 1 }
        return ((index + step) % count + count) % count
    }
}

/// The matches as the transcript body marks them.
struct FindMarks: Equatable {
    var matches: [TranscriptFind.Match] = []
    var current: Int?
}
