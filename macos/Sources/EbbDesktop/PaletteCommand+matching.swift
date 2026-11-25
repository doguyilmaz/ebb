import Foundation

extension PaletteCommand {
    func matchScore(_ query: String) -> Int? {
        let query = Self.fold(query)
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

    private static func fold(_ value: String) -> String {
        value.folding(options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive], locale: Locale(identifier: "en_US_POSIX"))
            .replacingOccurrences(of: "’", with: "'")
            .split(whereSeparator: \.isWhitespace).joined(separator: " ")
    }
}
