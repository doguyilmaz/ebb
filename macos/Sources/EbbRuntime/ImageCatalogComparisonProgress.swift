public enum ImageCatalogComparisonProgress: Sendable, Equatable {
    case loading(completed: Int, total: Int)
    /// Includes the reference once, even when it is checked again in another batch.
    case comparing(completed: Int, total: Int)
    case validating(completed: Int, total: Int)
}
