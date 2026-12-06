import Foundation

public struct DuplicateReviewReceipt: Codable, Sendable, Equatable {
    public let keptCount: Int
    public let locationsSaved: Bool

    public init(keptCount: Int, locationsSaved: Bool) {
        self.keptCount = keptCount
        self.locationsSaved = locationsSaved
    }
}
