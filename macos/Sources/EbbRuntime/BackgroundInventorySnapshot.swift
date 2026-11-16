import Foundation

public struct BackgroundInventorySnapshot: Sendable {
    public let items: [BackgroundItem]
    public let unreadableSources: [BackgroundItemScope]
    public let limited: Bool
    public let checkedAt: Date
    private let applicationMatches: [String: [BackgroundApplicationMatch]]

    init(items: [BackgroundItem], unreadableSources: [BackgroundItemScope], limited: Bool, checkedAt: Date) {
        self.items = items; self.unreadableSources = unreadableSources
        self.limited = limited; self.checkedAt = checkedAt
        // Built by the inventory actor once. Opening/searching a sheet must not
        // repeatedly walk every argument/association on the main actor.
        var index: [String: [BackgroundApplicationMatch]] = [:]
        for item in items {
            for (path, references) in Dictionary(grouping: item.applicationReferences, by: \.applicationPath) {
                index[path, default: []].append(BackgroundApplicationMatch(item: item, references: references))
            }
        }
        applicationMatches = index
    }

    public func references(to applicationPath: String) -> [BackgroundApplicationMatch] {
        applicationMatches[applicationPath] ?? []
    }
}
