struct HistoryComparisonKey: Hashable {
    let client: ObjectIdentifier?
    let root: String
    let from: String
    let to: String
    let revision: Int
    let attempt: Int
}
