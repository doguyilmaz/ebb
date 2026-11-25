import Combine
import EbbCore
import Foundation

@MainActor
final class DuplicateChoices: ObservableObject {
    @Published var kept: [String: String] = [:]
    @Published var selectedGroupID: String?
    @Published var compared: [String: String] = [:]
    @Published var filter = ""
    @Published var category: DuplicateFileCategory = .all
    @Published var order: DuplicateMatchOrder = .space
    @Published var scopePath: String?
    @Published var scopeRoot: String?
    @Published var independentFolder: String? {
        didSet {
            if oldValue != independentFolder { resetResultChoices() }
        }
    }
    @Published var referencePath: String?
    @Published var referenceRoot: String?
    @Published var choosingFolder = false
    // Presentation survives refreshed result trees; removal choices do not.
    @Published var comparisonExpanded = false
    var collapsedGroups: Set<String> = []
    var scrollPosition: CGFloat = 0
    var comparisonScrollPositions: [String: CGFloat] = [:]
    let previews = DuplicatePreviewCache()

    var resultFilter: DuplicateResultFilter { .init(query: filter, category: category, order: order) }

    func resetResultChoices() {
        if !kept.isEmpty { kept.removeAll() }
        if !compared.isEmpty { compared.removeAll() }
        comparisonScrollPositions.removeAll()
        previews.clear()
    }

    func scope(for root: String?) -> String? { root == scopeRoot ? scopePath : nil }
    func reference(for root: String?) -> String? { root == referenceRoot ? referencePath : nil }
    func clearReference() { referencePath = nil; referenceRoot = nil }
    func keep(_ path: String, in group: DuplicateGroup) {
        guard group.copies.contains(where: { $0.path == path }) else { return }
        let previousKeeper = group.copyToKeep(preferred: kept[group.id])?.path
        if comparison(in: group)?.path == path {
            compared[group.id] = previousKeeper
        }
        selectedGroupID = group.id
        kept[group.id] = path
    }

    func compare(_ path: String, in group: DuplicateGroup) {
        guard path != group.copyToKeep(preferred: kept[group.id])?.path,
              group.copies.contains(where: { $0.path == path }), compared[group.id] != path else { return }
        compared[group.id] = path
    }

    func comparison(in group: DuplicateGroup, keeping currentKeeper: String? = nil) -> DuplicateCopy? {
        let keeper = currentKeeper ?? group.copyToKeep(preferred: kept[group.id])?.path
        return group.copies.first { $0.path == compared[group.id] && $0.path != keeper }
            ?? group.copies.first { $0.path != keeper }
    }
}
