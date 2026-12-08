import Foundation

public struct BackgroundInventorySnapshot: Sendable {
    public let items: [BackgroundItem]
    public let unreadableSources: [BackgroundItemScope]
    public let limited: Bool
    public let checkedAt: Date
    private let applicationMatches: [Data: [BackgroundApplicationMatch]]
    private let identifierMatches: [String: [BackgroundApplicationMatch]]

    init(items: [BackgroundItem], unreadableSources: [BackgroundItemScope], limited: Bool, checkedAt: Date) {
        self.items = items; self.unreadableSources = unreadableSources
        self.limited = limited; self.checkedAt = checkedAt
        // Built by the inventory actor once. Opening/searching a sheet must not
        // repeatedly walk every argument/association on the main actor.
        var index: [Data: [BackgroundApplicationMatch]] = [:]
        var identifiers: [String: [BackgroundApplicationMatch]] = [:]
        for item in items {
            var paths: [Data: [BackgroundApplicationReference]] = [:]
            var declared: [String: [BackgroundApplicationReference]] = [:]
            for reference in item.applicationReferences {
                for path in reference.applicationPaths { paths[Data(path.utf8), default: []].append(reference) }
                if let identifier = reference.declaredIdentifier { declared[identifier, default: []].append(reference) }
            }
            for (path, references) in paths {
                index[path, default: []].append(BackgroundApplicationMatch(item: item, references: references))
            }
            for (identifier, references) in declared {
                identifiers[identifier, default: []].append(BackgroundApplicationMatch(item: item, references: references))
            }
        }
        applicationMatches = index
        identifierMatches = identifiers
    }

    public func references(to applicationPath: String, historicalIdentifier: String? = nil) -> [BackgroundApplicationMatch] {
        let direct = applicationMatches[Data(applicationPath.utf8)] ?? []
        guard let identifier = historicalIdentifier, !identifier.isEmpty else { return direct }
        // Historical joins remain observational even when another installed copy
        // now resolves the same identifier. Keep that current location visible.
        let declared = identifierMatches[identifier] ?? []
        var result = direct
        var positions = Dictionary(uniqueKeysWithValues: direct.enumerated().map { (Data($0.element.item.id.utf8), $0.offset) })
        for match in declared {
            let id = Data(match.item.id.utf8)
            if let index = positions[id] {
                let wanted = Set(result[index].references + match.references)
                result[index] = BackgroundApplicationMatch(item: match.item, references: match.item.applicationReferences.filter { wanted.contains($0) })
            } else {
                positions[id] = result.count
                result.append(match)
            }
        }
        return result
    }
}
