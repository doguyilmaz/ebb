import EbbCore
import SwiftUI

@MainActor
final class AppRemovalState: ObservableObject {
    private(set) var inventory: AppFileInventory
    @Published var selected: Set<String>

    init(app: InstalledApp) {
        inventory = AppFileInventory(app: app)
        selected = inventory.removablePaths
    }

    func update(_ app: InstalledApp) {
        inventory = AppFileInventory(app: app)
        selected.formIntersection(inventory.removablePaths)
    }
}
