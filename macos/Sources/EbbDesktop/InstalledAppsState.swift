import EbbCore
import Foundation
import SwiftUI

@MainActor
final class InstalledAppsState: ObservableObject {
    struct ReviewDestination {
        let name: String
        let path: String
        let bundleId: String?

        func matches(path: String, bundleId: String) -> Bool {
            self.path.utf8.elementsEqual(path.utf8) && (self.bundleId == nil || self.bundleId == bundleId)
        }
    }

    @Published var page: AppsPage = .library
    @Published var choosingApplication = false
    @Published var layout: AppLibraryLayout { didSet { preferences.set(layout.rawValue, forKey: "apps.layout") } }
    @Published var selectedPath: String?
    @Published private(set) var reviewDestination: ReviewDestination?
    @Published var filter: String {
        didSet {
            guard !FilePathKey.matches(filter, oldValue) else { return }
            preferences.set(filter, forKey: "apps.filter")
            publishMatches()
        }
    }
    @Published var sort: String {
        didSet {
            guard sort != oldValue else { return }
            preferences.set(sort, forKey: "apps.sort")
            if !usesLiveCatalogue { listContext = UUID(); rebuild() }
        }
    }
    @Published private(set) var listing = InstalledAppsListing(apps: [])
    @Published private(set) var catalogue: ApplicationCatalogue?
    @Published private(set) var catalogueReadID = UUID()
    @Published var showsDiskScan = false {
        didSet {
            guard showsDiskScan != oldValue else { return }
            listContext = UUID()
            rebuild()
            reconcileSelection()
        }
    }
    @Published private(set) var chosenPaths: [String] = []
    let freshness: AppLibraryFreshnessState
    let listPosition = AppLibraryReadingPosition()
    let gridPosition = AppLibraryReadingPosition()
    let installerDiscovery = AppInstallerDiscoverySession()
    var pendingURL: URL? { didSet { pendingInstallerIdentity = nil } }
    var pendingInstallerIdentity: ApplicationMetadata?
    var sourceRequest = UUID()
    private(set) var listContext = UUID()
    private var orderedListing = InstalledAppsListing(apps: [])
    private var inventory: [InstalledApp] = []
    private var inventoryRows: [FilePathKey: Int] = [:]
    private var catalogueRows: [FilePathKey: ApplicationMetadata] = [:]
    private var removalChoices: [FilePathKey: Set<String>] = [:]
    private let preferences: UserDefaults
    var usesLiveCatalogue: Bool { catalogue != nil && !showsDiskScan }
    var unavailableReviewDestination: ReviewDestination? { selectedPath == nil ? reviewDestination : nil }

    init(preferences: UserDefaults = .standard, freshness: AppLibraryFreshnessState = AppLibraryFreshnessState()) {
        self.freshness = freshness
        self.preferences = preferences
        layout = preferences.string(forKey: "apps.layout").flatMap(AppLibraryLayout.init(rawValue:)) ?? .list
        filter = preferences.string(forKey: "apps.filter") ?? ""
        let stored = preferences.string(forKey: "apps.sort") ?? "total"
        sort = ["total", "name", "library"].contains(stored) ? stored : "total"
    }

    func removalChoice(for path: String) -> Set<String>? { removalChoices[FilePathKey(path: path)] }
    func entry(at path: String?) -> ApplicationLibraryEntry? {
        guard let key = path.map(FilePathKey.init) else { return nil }
        if usesLiveCatalogue { return catalogueRows[key].map(ApplicationLibraryEntry.live) }
        return inventoryRows[key].map { .scanned(inventory[$0]) }
    }

    func selectApp(_ path: String?, revealing: Bool = false) {
        guard let entry = entry(at: path) else { return }
        if revealing { listContext = UUID() }
        reviewDestination = nil
        selectedPath = entry.path
    }

    func returnToReviewedApp(_ destination: ReviewDestination) {
        listContext = UUID()
        reviewDestination = destination
        reconcileSelection()
    }

    func reconcileSelection() {
        if let destination = reviewDestination {
            let match = entry(at: destination.path).flatMap { entry in
                destination.matches(path: entry.path, bundleId: entry.bundleId) ? entry.path : nil
            }
            if !FilePathKey.matches(selectedPath, match) { selectedPath = match }
        } else if entry(at: selectedPath) == nil, !FilePathKey.matches(selectedPath, listing.paths.first) {
            selectedPath = listing.paths.first
        }
    }
    func rememberRemovalChoice(_ paths: Set<String>, for app: String) {
        let key = FilePathKey(path: app)
        guard inventoryRows[key] != nil else { return }
        removalChoices[key] = paths
    }
    func replaceInventory(_ apps: [InstalledApp]) {
        guard inventory != apps else { return }
        let previous = inventory
        let previousRows = inventoryRows
        inventory = apps
        inventoryRows = [:]
        inventoryRows.reserveCapacity(apps.count)
        for (index, app) in apps.enumerated() {
            let key = FilePathKey(path: app.path)
            if inventoryRows[key] == nil { inventoryRows[key] = index }
        }
        removalChoices = removalChoices.reduce(into: [:]) { choices, draft in
            let (path, selected) = draft
            guard let oldIndex = previousRows[path], let newIndex = inventoryRows[path] else { return }
            let earlier = previous[oldIndex], current = apps[newIndex]
            guard !selected.isEmpty, current.sameSavedInstallation(as: earlier) else {
                choices[path] = []
                return
            }
            if earlier == current {
                choices[path] = selected
                return
            }
            let shared = Set(current.sharedPaths)
            var retained = Set<String>()
            if current.bundleKeptReason == nil, selected.containsExactPath(current.path) {
                retained.insert(current.path)
            }
            for target in current.leftovers where target.path != current.path && selected.containsExactPath(target.path) {
                if current.keptReason(for: target, shared: shared) == nil { retained.insert(target.path) }
            }
            choices[path] = retained
        }
        guard !usesLiveCatalogue else { return }
        rebuild()
        reconcileSelection()
    }

    func includeChosenPaths(_ paths: [String]) -> Bool {
        var known = FilePathSet(chosenPaths).keys
        let additions = paths.filter { known.insert(FilePathKey(path: $0)).inserted }
        guard chosenPaths.count + additions.count <= 31 else { return false }
        if !additions.isEmpty { chosenPaths.append(contentsOf: additions) }
        return true
    }

    func replaceCatalogue(_ catalogue: ApplicationCatalogue) {
        catalogueReadID = UUID()
        let previous = self.catalogue
        guard previous != catalogue else { return }
        if previous == nil && !showsDiskScan { listContext = UUID() }
        self.catalogue = catalogue
        guard previous?.apps != catalogue.apps else { return }
        catalogueRows = catalogue.apps.reduce(into: [:]) { rows, app in
            let key = FilePathKey(path: app.path)
            if rows[key] == nil { rows[key] = app }
        }
        guard !showsDiskScan else { return }
        rebuild()
        reconcileSelection()
    }

    func resetConnection() {
        if pendingInstallerIdentity != nil { pendingURL = nil }
        listContext = UUID()
        installerDiscovery.reset()
        catalogue = nil; catalogueRows = [:]; chosenPaths = []; inventory = []; inventoryRows = [:]; showsDiskScan = false
        removalChoices = [:]; reviewDestination = nil; selectedPath = nil
        orderedListing = InstalledAppsListing(apps: []); listing = orderedListing
        sourceRequest = UUID()
    }

    private func rebuild() {
        if let catalogue, !showsDiskScan {
            orderedListing = InstalledAppsListing(catalogue: InstalledAppsOrdering.ordered(catalogue.apps))
        } else {
            orderedListing = InstalledAppsListing(apps: InstalledAppsOrdering.ordered(inventory, sort: sort))
        }
        listing = orderedListing.matching(filter)
    }

    private func publishMatches() {
        let matches = orderedListing.matching(filter)
        guard listing !== matches else { return }
        listContext = UUID()
        listing = matches
        reconcileSelection()
    }
}
