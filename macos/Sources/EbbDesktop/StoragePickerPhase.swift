import EbbCore

enum StoragePickerPhase: Equatable {
    case loading
    case ready(StorageLocationCatalog, legacy: Bool)
    case failed(String)
    case disconnected

    var sources: [StoragePickerSource] {
        guard case .ready(let catalog, _) = self else { return [] }
        return catalog.disks.map(StoragePickerSource.disk) + catalog.folders.map(StoragePickerSource.folder)
    }
    var status: String {
        switch self {
        case .loading: "Reading locations…"
        case .disconnected: "Connect to ebb to read locations."
        case .failed: "Locations couldn’t be read. Try refreshing."
        case .ready(let catalog, let legacy):
            legacy ? "Update the background service to discover cloud folders." : catalog.truncated || !catalog.issues.isEmpty ? "Some locations couldn’t be listed. You can choose a folder." : "Locations loaded. Scanning never removes files."
        }
    }
    var details: String? {
        switch self {
        case .failed(let message): return message
        case .ready(let catalog, _):
            let issues = catalog.issues.map { $0.path + " — " + ($0.reason == "permission-required" ? "Access needed" : "Metadata unavailable") }
            let lines = issues + (catalog.truncated ? ["The location list reached its discovery limit. Choose a folder to use a location that is not shown."] : [])
            return lines.isEmpty ? nil : lines.joined(separator: "\n\n")
        default: return nil
        }
    }
}
