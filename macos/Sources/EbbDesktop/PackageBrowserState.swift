import Combine
import EbbCore
import Foundation

@MainActor
final class PackageBrowserState: ObservableObject {
    @Published var query = "" { didSet { if query != oldValue { rebuild(resetPosition: true) } } }
    @Published var scope: PackageScope = .all { didSet { if scope != oldValue { rebuild(resetPosition: true) } } }
    @Published var sort: PackageSort = .size { didSet { if sort != oldValue { sortEntries(); rebuild(resetPosition: true) } } }
    @Published private(set) var listing: [PackageEntry] = []
    @Published private(set) var selectedID: String?
    @Published var selectedProject: String?
    private var inventory: PackageInventory?
    private var entries: [PackageEntry] = []
    var position: CGFloat = 0
    private(set) var listContext = UUID()
    var selected: PackageEntry? { selectedID.flatMap { id in listing.first { $0.id == id } } }
    var totalCount: Int { entries.count }

    func replace(_ inventory: PackageInventory?) {
        guard self.inventory != inventory else { return }
        self.inventory = inventory
        entries = (inventory?.packages.map(PackageEntry.init) ?? []) + (inventory?.cache.map(PackageEntry.init) ?? [])
        sortEntries()
        rebuild(resetPosition: false)
    }
    func select(_ id: String?) {
        selectEntry(id.flatMap { id in listing.first { $0.id == id } })
    }
    private func selectEntry(_ entry: PackageEntry?) {
        let changed = selectedID != entry?.id
        selectedID = entry?.id
        if changed || !((entry?.projects ?? []).contains(selectedProject ?? "")) { selectedProject = entry?.projects.first }
    }
    func reset() {
        inventory = nil; entries = []; listing = []; selectedID = nil; selectedProject = nil
        query = ""; scope = .all; sort = .size; position = 0; listContext = UUID()
    }
    private func rebuild(resetPosition: Bool) {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let scope = scope
        listing = scope == .all && text.isEmpty ? entries : entries.filter { entry in
            (scope == .all || (scope == .cache) == entry.isCache) && entry.matches(text)
        }
        let retained = selectedID.flatMap { id in listing.first { $0.id == id } }
        selectEntry(retained ?? listing.first)
        if resetPosition { position = 0; listContext = UUID() }
    }

    private func sortEntries() {
        let sort = sort
        entries.sort { first, second in
            if sort == .size && first.bytes != second.bytes { return first.bytes > second.bytes }
            if sort == .copies && (first.copies ?? 0) != (second.copies ?? 0) { return (first.copies ?? 0) > (second.copies ?? 0) }
            let order = first.name.localizedStandardCompare(second.name)
            return order == .orderedSame ? first.id < second.id : order == .orderedAscending
        }
    }
}
