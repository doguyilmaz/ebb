import EbbRuntime

/// Presentation join only. Does not add anything to AppFileInventory or a removal plan.
struct AppBackgroundRelationship: Identifiable {
    let item: BackgroundItem
    let references: [BackgroundApplicationReference]
    var id: FilePathKey { FilePathKey(path: item.path) }

    static func matching(path: String, context: AppBackgroundReferenceContext = .installed, in snapshot: BackgroundInventorySnapshot?) -> [Self] {
        (snapshot?.references(to: path, historicalIdentifier: context.historicalIdentifier) ?? []).map { Self(item: $0.item, references: $0.references) }
    }
}
