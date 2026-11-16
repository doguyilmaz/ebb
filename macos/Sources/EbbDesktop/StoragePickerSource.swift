import EbbCore
import Foundation

enum StoragePickerSource: Equatable, Identifiable {
    case disk(MountedDisk)
    case folder(StorageFolderCandidate)

    var id: String {
        switch self { case .disk: "disk:" + path; case .folder: "folder:" + path }
    }
    var path: String {
        switch self { case .disk(let value): value.path; case .folder(let value): value.path }
    }
    var name: String {
        switch self { case .disk(let value): value.name; case .folder(let value): value.name }
    }
    var symbol: String {
        switch self {
        case .disk(let value): value.boot ? "internaldrive" : value.network ? "network" : "externaldrive"
        case .folder: "folder"
        }
    }
    @MainActor var summary: String {
        switch self {
        case .disk(let value):
            return DiskFormat.bytes(value.free) + " free" + (value.readOnly ? " · Read only" : value.network ? " · Network" : "")
        case .folder(let value):
            switch value.state {
            case "placeholder": return "Not downloaded"
            case "observed": return value.observation?.nativeSyncRoot == true ? "Cloud-synced folder" : "Folder location"
            default: return value.reason == "permission-required" ? "Access needed" : value.reason == "alias-not-followed" ? "Folder shortcut" : "Couldn’t verify"
            }
        }
    }
    var canScan: Bool {
        switch self {
        case .disk: return true
        case .folder(let value): return value.state == "observed" && value.observation?.identity.isEmpty == false
        }
    }
    var objectIdentity: String? {
        guard case .folder(let value) = self else { return nil }
        return value.observation?.identity
    }
    var explanation: String {
        switch self {
        case .disk(let value):
            return value.network ? "Keep this volume connected while scanning. Network access can take longer." : "See how space is used on this disk. Scanning does not remove files."
        case .folder(let value):
            if value.state == "placeholder" { return "Download this folder in Finder first, then refresh this list. ebb does not download files to populate this list." }
            if !canScan { return "Open the location in Finder to check access, or choose a folder yourself. Refresh after resolving access." }
            return "Scan downloaded contents. Online-only items can be skipped. Changes to synced files can affect your other devices."
        }
    }
    var provenance: String? {
        guard case .folder(let value) = self else { return nil }
        return value.origin == "file-provider-container" ? "Found in CloudStorage. Provider availability may change." : "Found at a common cloud-folder location. The name alone does not confirm syncing."
    }

    func matchesCurrent(_ other: StoragePickerSource) -> Bool {
        switch (self, other) {
        case (.folder(let before), .folder(let after)):
            return before.path == after.path && before.observation == after.observation && other.canScan
        case (.disk(let before), .disk(let after)):
            // Free space changes normally; this checks mount-list continuity,
            // not a durable volume UUID or permission for cleanup.
            return before.path == after.path && before.fs == after.fs && before.boot == after.boot && before.readOnly == after.readOnly && before.network == after.network && before.name == after.name
        default: return false
        }
    }
}
