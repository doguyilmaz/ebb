import EbbCore
import Foundation
import SwiftUI

@MainActor
final class InstalledAppsState: ObservableObject {
    @Published var page: AppsPage = .library
    @Published var choosingApplication = false
    @Published var layout: AppLibraryLayout { didSet { preferences.set(layout.rawValue, forKey: "apps.layout") } }
    @Published var selectedPath: String?
    @Published var filter: String { didSet { if filter != oldValue { preferences.set(filter, forKey: "apps.filter"); listContext = UUID(); rebuild() } } }
    @Published var sort: String { didSet { if sort != oldValue { preferences.set(sort, forKey: "apps.sort"); listContext = UUID(); rebuild() } } }
    @Published private(set) var listing = InstalledAppsListing(apps: [])
    @Published private(set) var catalogue: ApplicationCatalogue?
    @Published private(set) var catalogueReadID = UUID()
    @Published var showsDiskScan = false {
        didSet {
            guard showsDiskScan != oldValue else { return }
            listContext = UUID()
            rebuild()
            if listing.row(for: selectedPath) == nil { selectedPath = listing.entries.first?.path }
        }
    }
    @Published private(set) var chosenPaths: [String] = []
    var pendingURL: URL?
    var sourceRequest = UUID()
    private(set) var listContext = UUID()
    private var inventory: [InstalledApp] = []
    private var catalogueRows: [String: ApplicationMetadata] = [:]
    private var removalChoices: [String: Set<String>] = [:]
    private var inventoryPaths: Set<String> = []
    private let preferences: UserDefaults
    var usesLiveCatalogue: Bool { catalogue != nil && !showsDiskScan }

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        layout = preferences.string(forKey: "apps.layout").flatMap(AppLibraryLayout.init(rawValue:)) ?? .list
        filter = preferences.string(forKey: "apps.filter") ?? ""
        let stored = preferences.string(forKey: "apps.sort") ?? "total"
        sort = ["total", "name", "library"].contains(stored) ? stored : "total"
    }

    func removalChoice(for path: String) -> Set<String>? { removalChoices[path] }
    func entry(at path: String?) -> ApplicationLibraryEntry? {
        guard let path else { return nil }
        if usesLiveCatalogue { return catalogueRows[path].map(ApplicationLibraryEntry.live) }
        return inventory.first { $0.path == path }.map(ApplicationLibraryEntry.scanned)
    }
    func rememberRemovalChoice(_ paths: Set<String>, for app: String) {
        guard inventoryPaths.contains(app) else { return }
        removalChoices[app] = paths
    }
    func replaceInventory(_ apps: [InstalledApp]) {
        guard inventory != apps else { return }
        inventory = apps
        guard !usesLiveCatalogue else { return }
        let paths = Set(apps.map(\.path))
        inventoryPaths = paths
        removalChoices = removalChoices.filter { paths.contains($0.key) }
        if let selectedPath, !paths.contains(selectedPath) { self.selectedPath = nil }
        rebuild()
        if selectedPath == nil { selectedPath = listing.apps.first?.path }
    }

    func includeChosenPath(_ path: String) -> Bool {
        if chosenPaths.contains(path) { return true }
        guard chosenPaths.count < 31 else { return false }
        chosenPaths.append(path)
        return true
    }

    func replaceCatalogue(_ catalogue: ApplicationCatalogue) {
        catalogueReadID = UUID()
        guard self.catalogue != catalogue else { return }
        self.catalogue = catalogue
        catalogueRows = catalogue.apps.reduce(into: [:]) { if $0[$1.path] == nil { $0[$1.path] = $1 } }
        guard !showsDiskScan else { return }
        inventoryPaths = Set(catalogue.apps.map(\.path))
        if let selectedPath, !inventoryPaths.contains(selectedPath) { self.selectedPath = nil }
        rebuild()
        if selectedPath == nil { selectedPath = listing.entries.first?.path }
    }

    func resetConnection() {
        catalogue = nil; catalogueRows = [:]; chosenPaths = []; inventory = []; inventoryPaths = []; showsDiskScan = false
        removalChoices = [:]; selectedPath = nil; listing = InstalledAppsListing(apps: [])
        sourceRequest = UUID()
    }

    private func rebuild() {
        if let catalogue, !showsDiskScan {
            let visible = catalogue.apps.filter { filter.isEmpty || $0.name.localizedCaseInsensitiveContains(filter) || $0.bundleId.localizedCaseInsensitiveContains(filter) }.sorted {
                let order = $0.name.localizedStandardCompare($1.name)
                return order == .orderedSame ? $0.path < $1.path : order == .orderedAscending
            }
            listing = InstalledAppsListing(catalogue: visible)
            return
        }
        listing = InstalledAppsListing(apps: InstalledAppsOrdering.visible(inventory, filter: filter, sort: sort))
    }
}
