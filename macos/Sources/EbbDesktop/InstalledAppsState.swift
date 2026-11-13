import Foundation
import SwiftUI

@MainActor
final class InstalledAppsState: ObservableObject {
    @Published var choosingApplication = false
    @Published var selectedPath: String?
    @Published var filter: String { didSet { preferences.set(filter, forKey: "apps.filter") } }
    @Published var sort: String { didSet { preferences.set(sort, forKey: "apps.sort") } }
    var pendingURL: URL?
    private let preferences: UserDefaults

    init(preferences: UserDefaults = .standard) {
        self.preferences = preferences
        filter = preferences.string(forKey: "apps.filter") ?? ""
        let stored = preferences.string(forKey: "apps.sort") ?? "total"
        sort = ["total", "name", "library"].contains(stored) ? stored : "total"
    }
}
