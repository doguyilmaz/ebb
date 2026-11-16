import EbbCore
import SwiftUI

@MainActor
final class AppRemovalState: ObservableObject {
    private(set) var inventory: AppFileInventory
    @Published var selected: Set<String> { didSet { selectionChanged(selected) } }
    private let selectionChanged: (Set<String>) -> Void

    init(app: InstalledApp, selection: Set<String>? = nil, selectionChanged: @escaping (Set<String>) -> Void = { _ in }) {
        inventory = AppFileInventory(app: app)
        selected = selection?.intersection(inventory.removablePaths) ?? inventory.initialSelection
        self.selectionChanged = selectionChanged
    }

    func update(_ app: InstalledApp) {
        inventory = AppFileInventory(app: app)
        selected.formIntersection(inventory.removablePaths)
    }
}
