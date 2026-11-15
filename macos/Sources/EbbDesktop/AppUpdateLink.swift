import EbbCore
import SwiftUI

struct AppUpdateLink: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var updates: AppUpdatesState
    let path: String
    init(store: EbbStore, app: InstalledApp) { self.init(store: store, path: app.path) }
    init(store: EbbStore, path: String) { self.store = store; updates = store.appUpdates; self.path = path }
    var body: some View {
        if let package = updates.package(at: path) {
            if package.canUpgrade {
                Button("Review update…") { Task { await store.reviewAppUpdate(package) } }.disabled(store.working || store.status?.sandboxed != false)
            } else {
                Button("Homebrew details…") { store.showAppsPage(.updates); updates.show(package.id) }.buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary)
            }
        }
    }
}
