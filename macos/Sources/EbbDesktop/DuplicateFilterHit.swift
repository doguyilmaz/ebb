struct DuplicateFilterHit: Equatable, Sendable {
    let first: String
    let second: String?

    func comparisonPath(keeping keeper: String?) -> String? {
        first == keeper ? second : first
    }
}
