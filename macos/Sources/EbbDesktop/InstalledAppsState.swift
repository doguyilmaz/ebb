import EbbCore
import Foundation
import SwiftUI

@MainActor
final class InstalledAppsState: ObservableObject {
    @Published var page: AppsPage = .library
    @Published var choosingApplication = false
    @Published var selectedPath: String?
    @Published var filter: String { didSet { if filter != oldValue { preferences.set(filter, forKey: "apps.filter"); rebuild() } } }
    @Published var sort: String { didSet { if sort != oldValue { preferences.set(sort, forKey: "apps.sort"); rebuild() } } }
    @Published private(set) var listing = InstalledAppsListing(apps: [])
    var pendingURL: URL?
    private var inventory: [InstalledApp] = []
    private var removalChoices: [String: Set<String>] = [:]
    private var inventoryPaths: Set<String> = []
    private let preferences: UserDefaults

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        filter = preferences.string(forKey: "apps.filter") ?? ""
        let stored = preferences.string(forKey: "apps.sort") ?? "total"
        sort = ["total", "name", "library"].contains(stored) ? stored : "total"
    }

    func removalChoice(for path: String) -> Set<String>? { removalChoices[path] }
    func rememberRemovalChoice(_ paths: Set<String>, for app: String) {
        guard inventoryPaths.contains(app) else { return }
        removalChoices[app] = paths
    }
    func replaceInventory(_ apps: [InstalledApp]) {
        guard inventory != apps else { return }
        inventory = apps
        let paths = Set(apps.map(\.path))
        inventoryPaths = paths
        removalChoices = removalChoices.filter { paths.contains($0.key) }
        if let selectedPath, !paths.contains(selectedPath) { self.selectedPath = nil }
        rebuild()
        if selectedPath == nil { selectedPath = listing.apps.first?.path }
    }

    private func rebuild() {
        listing = InstalledAppsListing(apps: InstalledAppsOrdering.visible(inventory, filter: filter, sort: sort))
    }
}
