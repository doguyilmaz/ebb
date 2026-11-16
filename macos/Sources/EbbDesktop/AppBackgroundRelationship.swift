import EbbRuntime

/// Presentation join only. Does not add anything to AppFileInventory or a removal plan.
struct AppBackgroundRelationship: Identifiable {
    let item: BackgroundItem
    let references: [BackgroundApplicationReference]
    var id: String { item.id }

    static func matching(path: String, in snapshot: BackgroundInventorySnapshot?) -> [Self] {
        (snapshot?.items ?? []).compactMap { item in
            let references = item.applicationReferences.filter { $0.applicationPath == path }
            return references.isEmpty ? nil : Self(item: item, references: references)
        }
    }
}
