struct DuplicateReviewDraft: Equatable {
    let revision: Int
    let filter: DuplicateResultFilter
    let keepers: [String: String]
    let skippedGroups: Set<String>
    let leftCopies: [String: Set<String>]
}
