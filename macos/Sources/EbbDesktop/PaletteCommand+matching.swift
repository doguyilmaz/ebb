import Foundation

extension PaletteCommand {
    func matchScore(_ query: String) -> Int? {
        matchScore(normalizedQuery: Self.normalizedMatchQuery(query))
    }

    static func normalizedMatchQuery(_ query: String) -> String { taskPhrase(fold(query)) }

    func matchScore(normalizedQuery query: String) -> Int? {
        guard !query.isEmpty else { return 0 }
        let title = Self.fold(title)
        let terms = query.split(whereSeparator: \.isWhitespace)
        let titleWords = title.split(whereSeparator: \.isWhitespace)
        let aliases = keywords.map(Self.fold)
        let words = (title + " " + aliases.joined(separator: " ")).split(whereSeparator: \.isWhitespace)
        guard terms.allSatisfy({ term in words.contains(where: { $0.hasPrefix(term) }) }) else { return nil }
        if title == query { return 1000 }
        if title.hasPrefix(query) { return 900 }
        if aliases.contains(query) { return 800 }
        if terms.allSatisfy({ term in titleWords.contains(where: { $0.hasPrefix(term) }) }) { return 700 }
        return 600
    }

    private static func taskPhrase(_ original: String) -> String {
        // Keep path- and filename-like queries literal. This normalization
        // only affects command matching; the file finder still sees the input.
        guard !original.contains("/"), !original.contains("\\"), !original.contains(".") else { return original }
        var phrase = original
        let question = phrase.hasSuffix("?")
        if question { phrase = String(phrase.dropLast()) }
        let introductions = ["how do i ", "how can i ", "where can i ", "where is ", "i want to ", "can i ", "please "]
        let introduction = introductions.first { phrase.hasPrefix($0) }
        if let introduction { phrase.removeFirst(introduction.count) }
        let terms = phrase.split(whereSeparator: \.isWhitespace)
        let meaningful = terms.filter { !["a", "an", "the", "my"].contains($0) }
        if !meaningful.isEmpty && (meaningful.count >= 2 || question || introduction != nil) {
            return meaningful.joined(separator: " ")
        }
        return original
    }

    private static func fold(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
