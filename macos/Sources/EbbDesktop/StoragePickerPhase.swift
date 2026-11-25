import EbbCore

enum StoragePickerPhase: Equatable {
    case loading
    case ready(StorageLocationCatalog, legacy: Bool)
    case retained(StorageLocationCatalog, refreshError: String)
    case failed(String)
    case disconnected

    var catalog: StorageLocationCatalog? {
        switch self {
        case .ready(let catalog, _), .retained(let catalog, _): catalog
        default: nil
        }
    }

    var sources: [StoragePickerSource] {
        guard let catalog else { return [] }
        return catalog.disks.map(StoragePickerSource.disk) + catalog.folders.map(StoragePickerSource.folder)
    }

    var canVerifySelection: Bool {
        if case .ready = self { return true }
        return false
    }
    var status: String {
        switch self {
        case .loading: "Reading locations…"
        case .disconnected: "Connect to ebb to read locations."
        case .failed: "Locations couldn’t be read. Try refreshing."
        case .retained: "Showing the last location list. Refresh to enable scanning from the list."
        case .ready(let catalog, let legacy):
            legacy ? "Update the background service to discover cloud folders." : catalog.truncated || !catalog.issues.isEmpty ? "Some locations couldn’t be listed. You can choose a folder." : "Locations loaded. Scanning never removes files."
        }
    }
    var hasDetails: Bool {
        switch self {
        case .failed, .retained: return true
        case .ready(let catalog, _):
            return !catalog.issues.isEmpty || catalog.truncated
        default: return false
        }
    }
}
