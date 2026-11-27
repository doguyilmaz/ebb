import EbbCore
import SwiftUI

struct AppUpdateLink: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var updates: AppUpdatesState
    @ObservedObject private var catalog: BrewState
    let path: String
    init(store: EbbStore, app: InstalledApp) { self.init(store: store, path: app.path) }
    init(store: EbbStore, path: String) { self.store = store; updates = store.appUpdates; catalog = store.brewState; self.path = path }
    var body: some View {
        if let package = updates.package(at: path), let executable = catalog.inventory?.executable {
            if package.canUpgrade && !catalog.inventoryNeedsRefresh {
                Button("Review update…") { Task { await store.reviewAppUpdate(package, from: executable) } }
                    .disabled(store.working || store.status?.sandboxed != false)
            } else {
                Button("Homebrew details…") {
                    guard catalog.inventory?.executable == executable, updates.package(at: path) == package else { return }
                    store.showAppsPage(.updates)
                    updates.show(package.id)
                }
            }
        }
    }
}
