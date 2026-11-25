import EbbCore
import Foundation

enum PaletteDestination {
    case page(SidebarSection), task(WorkspaceQuickAction), help, changes(SavedScanSource), fullScan(SavedScanSource), chooseFolder
    case disk(MountedDisk, DiskShortcuts), preset(String), file(FileItem, SavedScanSource), appUpdates

    @MainActor func perform(in store: EbbStore) {
        switch self {
        case .page(let page): store.section = page
        case .task(let action): action.perform(in: store)
        case .help: store.showHelp = true
        case .changes(let source): Task { await source.checkChanges(in: store) }
        case .fullScan(let source):
            Task {
                guard source.owns(store) else {
                    store.error = "The scan location changed. Open Search again to choose the current location."
                    return
                }
                if let scan = source.scan {
                    await store.scan(root: scan.root, full: true, expectedRootIdentity: scan.rootIdentity)
                } else {
                    store.showStoragePicker = true
                }
            }
        case .chooseFolder: store.showStoragePicker = true
        case .appUpdates: store.showAppsPage(.updates)
        case .disk(let disk, let shortcuts): Task { await shortcuts.activate(disk, in: store) }
        case .preset(let id): Task { await store.plan(.init(preset: id, source: "ui")) }
        case .file(let item, let source):
            Task {
                guard source.owns(store), !Task.isCancelled else { return }
                let folder = item.kind == "dir" ? item.path : URL(fileURLWithPath: item.path).deletingLastPathComponent().path
                await store.openFolder(folder)
                if item.kind != "dir", !Task.isCancelled, source.owns(store), store.section == .explore,
                   store.pendingFolderPath == folder || store.path == folder {
                    store.exploreState.detailTarget = PathDetailTarget(item: item)
                }
            }
        }
    }
}
