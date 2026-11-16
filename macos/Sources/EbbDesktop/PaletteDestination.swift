import EbbCore
import Foundation

enum PaletteDestination {
    case page(SidebarSection), task(WorkspaceQuickAction), help, changes, fullScan, chooseFolder
    case disk(String), preset(String), file(FileItem), appUpdates

    @MainActor func perform(in store: EbbStore) {
        switch self {
        case .page(let page): store.section = page
        case .task(let action): action.perform(in: store)
        case .help: store.showHelp = true
        case .changes: Task { await store.scan(root: store.status?.last?.root, full: false) }
        case .fullScan: Task { await store.scan(root: store.status?.last?.root, full: true) }
        case .chooseFolder: store.showStoragePicker = true
        case .appUpdates: store.showAppsPage(.updates)
        case .disk(let path): Task { await store.scan(root: path, bindChosenLocation: true) }
        case .preset(let id): Task { await store.plan(.init(preset: id, source: "ui")) }
        case .file(let item):
            Task {
                await store.openFolder(item.kind == "dir" ? item.path : URL(fileURLWithPath: item.path).deletingLastPathComponent().path)
                if item.kind != "dir" { store.exploreState.detailTarget = PathDetailTarget(item: item) }
            }
        }
    }
}
