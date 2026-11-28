import Foundation

enum WorkspaceQuickAction: String, CaseIterable, Identifiable {
    case cleanup, apps, largeFiles, developer, leftovers, duplicates, background, maintenance, systemActivity
    var id: Self { self }
    var title: String {
        switch self {
        case .cleanup: "Review cleanup"
        case .apps: "Remove or reset an app"
        case .largeFiles: "Find large files"
        case .developer: "Review developer files"
        case .leftovers: "Find leftovers in the scan"
        case .duplicates: "Find duplicate files"
        case .background: "Review background helpers"
        case .maintenance: "Fix previews and search"
        case .systemActivity: "See what’s busy"
        }
    }
    var symbol: String {
        switch self {
        case .cleanup: "sparkles"
        case .apps: "square.grid.2x2"
        case .largeFiles: "doc"
        case .developer: "hammer"
        case .leftovers: "shippingbox"
        case .duplicates: "doc.on.doc"
        case .background: "app.connected.to.app.below.fill"
        case .maintenance: "wrench.adjustable"
        case .systemActivity: "waveform.path.ecg"
        }
    }

    @MainActor func perform(in store: EbbStore) {
        switch self {
        case .cleanup: store.showCleanup()
        case .apps: store.showAppsPage(.library)
        case .largeFiles: store.showLargeFiles()
        case .developer: store.showCleanup(category: "developer")
        case .leftovers: store.showCleanup(category: "leftover")
        case .duplicates: store.showDuplicates(.exact)
        case .background: store.section = .background
        case .maintenance: store.section = .maintenance
        case .systemActivity: store.section = .systemActivity
        }
    }
}
