import Foundation
import SwiftUI

@MainActor
final class InstalledAppsState: ObservableObject {
    @Published var page: AppsPage = .library
    @Published var choosingApplication = false
    @Published var selectedPath: String?
    @Published var filter: String { didSet { preferences.set(filter, forKey: "apps.filter") } }
    @Published var sort: String { didSet { preferences.set(sort, forKey: "apps.sort") } }
    var pendingURL: URL?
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
    func reconcileInventory(_ paths: Set<String>) {
        inventoryPaths = paths
        removalChoices = removalChoices.filter { paths.contains($0.key) }
        if let selectedPath, !paths.contains(selectedPath) { self.selectedPath = nil }
    }
}
