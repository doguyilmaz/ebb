import Foundation

public struct BackgroundInventorySnapshot: Sendable {
    public let items: [BackgroundItem]
    public let unreadableSources: [BackgroundItemScope]
    public let limited: Bool
    public let checkedAt: Date
}
