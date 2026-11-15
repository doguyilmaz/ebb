import EbbCore
import SwiftUI

struct AppUpdateLink: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var updates: AppUpdatesState
    let app: InstalledApp
    init(store: EbbStore, app: InstalledApp) { self.store = store; updates = store.appUpdates; self.app = app }
    var body: some View {
        if let package = updates.package(at: app.path) {
            if package.canUpgrade {
                Button("Review update…") { Task { await store.reviewAppUpdate(package) } }.disabled(store.working || store.status?.sandboxed != false)
            } else {
                Button("Homebrew details…") { store.showAppsPage(.updates); updates.show(package.id) }.buttonStyle(.borderless).foregroundStyle(EbbTheme.secondary)
            }
        }
    }
}
