import EbbCore
import SwiftUI

@MainActor
final class AppRemovalState: ObservableObject {
    private var app: InstalledApp
    private(set) var inventory: AppFileInventory
    @Published var selected: Set<String> { didSet { selectionChanged(app, selected) } }
    private let selectionChanged: (InstalledApp, Set<String>) -> Void

    init(app: InstalledApp, selection: Set<String>? = nil, selectionChanged: @escaping (InstalledApp, Set<String>) -> Void = { _, _ in }) {
        self.app = app
        inventory = AppFileInventory(app: app)
        selected = selection?.filter(inventory.removablePaths.containsExactPath) ?? inventory.initialSelection
        self.selectionChanged = selectionChanged
    }

    func update(_ app: InstalledApp) {
        let same = app.sameSavedInstallation(as: self.app)
        self.app = app
        inventory = AppFileInventory(app: app)
        selected = same ? selected.filter(inventory.removablePaths.containsExactPath) : []
    }
}
