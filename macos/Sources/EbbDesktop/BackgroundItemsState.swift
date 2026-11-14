import EbbRuntime
import Foundation
import SwiftUI

@MainActor
final class BackgroundItemsState: ObservableObject {
    @Published var query = ""
    @Published var filter: BackgroundItemFilter = .all
    @Published private(set) var snapshot: BackgroundInventorySnapshot?
    @Published private(set) var loading = false
    @Published private(set) var error: String?
    @Published private(set) var revision = 0
    private let inventory: BackgroundInventory
    private var loadedRevision: Int?
    private var request: UUID?

    init(inventory: BackgroundInventory = BackgroundInventory()) { self.inventory = inventory }
    func requestRefresh() { revision += 1 }

    func load() async {
        guard loadedRevision != revision else { return }
        let current = UUID()
        let requestedRevision = revision
        request = current
        loading = true
        error = nil
        defer { if request == current { loading = false } }
        do {
            let value = try await inventory.scan()
            try Task.checkCancellation()
            guard request == current else { return }
            snapshot = value
            loadedRevision = requestedRevision
        } catch is CancellationError {
        } catch {
            if request == current { self.error = error.localizedDescription }
        }
    }
}
