public struct ReviewsResponse: Codable, Sendable, Equatable {
    public let reviews: [PendingReview]
    public init(reviews: [PendingReview] = []) { self.reviews = reviews }
}
