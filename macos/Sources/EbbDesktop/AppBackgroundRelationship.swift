import EbbRuntime

/// Presentation join only. Does not add anything to AppFileInventory or a removal plan.
struct AppBackgroundRelationship: Identifiable {
    let item: BackgroundItem
    let references: [BackgroundApplicationReference]
    var id: String { item.id }

    static func matching(path: String, in snapshot: BackgroundInventorySnapshot?) -> [Self] {
        (snapshot?.references(to: path) ?? []).map { Self(item: $0.item, references: $0.references) }
    }
}
