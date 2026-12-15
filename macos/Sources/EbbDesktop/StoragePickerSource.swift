import EbbCore
import Foundation

enum StoragePickerScope: String, CaseIterable {
    case all = "All", disks = "Disks", cloud = "Cloud folders"

    func includes(_ source: StoragePickerSource) -> Bool {
        switch (self, source) {
        case (.all, _), (.disks, .disk), (.cloud, .folder): true
        default: false
        }
    }
}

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
        case .folder(let value): value.state == "placeholder" ? "icloud" : "folder"
        }
    }
    @MainActor var summary: String {
        switch self {
        case .disk(let value):
            let label = value.readOnly ? "Read only" : value.network ? "Network" : value.boot ? nil : "Local volume"
            let free = value.capacity == 0 && value.free == 0 ? "Space unknown" : DiskFormat.bytes(value.free) + " free"
            return [free, label].compactMap { $0 }.joined(separator: " · ")
        case .folder(let value):
            switch value.state {
            case "placeholder": return "Online only · Not downloaded"
            case "observed":
                if value.observation?.nativeSyncRoot == true { return "Cloud-synced folder" }
                if value.origin == "dropbox-account" { return "Dropbox folder" }
                if value.origin == "file-provider-container" { return "CloudStorage folder" }
                return "Folder location"
            default:
                return value.reason == "permission-required" ? "Access needed" : value.reason == "alias-not-followed" ? "Folder shortcut" : "Couldn’t verify"
            }
        }
    }
    @MainActor var detailSummary: String {
        switch self {
        case .disk(let value):
            let space = value.capacity > 0
                ? "\(DiskFormat.bytes(value.free)) free of \(DiskFormat.bytes(value.capacity))"
                : value.free == 0 ? nil : "\(DiskFormat.bytes(value.free)) free"
            let role = value.readOnly ? "Read only" : value.network ? "Network" : value.boot ? "Startup disk" : "Local volume"
            return [space, role].compactMap { $0 }.joined(separator: " · ")
        case .folder(let value):
            switch value.state {
            case "placeholder": return "Online only · Not downloaded"
            case "observed": return summary + " · Downloaded files only"
            default: return summary
            }
        }
    }
    var canScan: Bool {
        switch self {
        case .disk: return rootIdentity != nil
        case .folder(let value): return value.state == "observed" && value.observation?.identity.isEmpty == false
        }
    }
    var objectIdentity: String? {
        guard case .folder(let value) = self else { return nil }
        return value.observation?.identity
    }
    var rootIdentity: String? {
        guard case .disk(let value) = self, let identity = value.scanIdentity,
              !identity.isEmpty, identity.utf8.count <= 160 else { return nil }
        return identity
    }
    var explanation: String {
        switch self {
        case .disk(let value):
            if value.network { return "Use Choose folder to select this network disk in Finder. Keep it connected while scanning." }
            if rootIdentity == nil { return "This disk couldn’t be verified from the list. Reconnect it and refresh, or select it using Choose folder." }
            if value.boot { return "Scans files on this Mac. Online-only items are skipped." }
            if value.readOnly { return "Scans the files stored on this volume while it stays connected. Nothing on the disk is modified." }
            return "Scans the files stored on this volume. Keep it connected during scanning and cleanup."
        case .folder(let value):
            if value.state == "placeholder" { return "Download this folder in Finder first, then refresh. Listing folders does not download their contents." }
            if value.reason == "permission-required" {
                return "Check access to this folder in Finder or macOS settings, then refresh locations."
            }
            if value.reason == "alias-not-followed" {
                return "Choose the original folder directly using Choose folder. Discovery does not follow folder shortcuts."
            }
            if !canScan { return "Open the location in Finder to check access, or choose a folder yourself. Refresh after resolving access." }
            if value.cleanupProtected == true {
                return "Scans downloaded files for local disk use. Online-only items are skipped without downloading."
            }
            return "Scans downloaded files for local disk use. Online-only items are skipped without downloading, and edits to synced files affect your other devices."
        }
    }

    var cleanupProtectionReason: String? {
        guard canScan else { return nil }
        switch self {
        case .disk(let disk) where disk.readOnly:
            return "This disk is mounted read-only, so files here cannot be modified or removed."
        case .folder(let folder) where folder.cleanupProtected == true:
            return "Removing synced files here can also delete them from cloud storage and your other devices."
        default:
            return nil
        }
    }

    private static func filesystemLabel(_ fs: String) -> String? {
        switch fs.lowercased() {
        case "": nil
        case "apfs": "APFS"
        case "exfat": "exFAT"
        case "hfs", "hfs+": "HFS+"
        case "msdos", "fat", "fat32": "FAT"
        case "ntfs": "NTFS"
        case "smbfs", "smb": "SMB"
        case "nfs": "NFS"
        case "webdav": "WebDAV"
        default: fs.uppercased()
        }
    }

    var provenance: String? {
        switch self {
        case .disk(let value):
            let role = value.boot ? "Startup disk" : value.network ? "Network volume" : "Local volume"
            let volume = [Self.filesystemLabel(value.fs), role].compactMap { $0 }.joined(separator: " · ")
            guard canScan else { return volume }
            if value.readOnly { return volume + " · Reconnect the same disk to browse or rescan later." }
            if value.boot { return volume + " · Review cleanup suggestions separately after the scan." }
            return volume + " · Cleanup only runs while this same disk is connected."
        case .folder(let value):
            let syncRoot = value.observation?.nativeSyncRoot == true
            if value.origin == "dropbox-account" {
                return syncRoot ? "Dropbox lists this folder in its account settings · Verified macOS sync root." : "Dropbox lists this folder in its account settings."
            }
            if value.origin == "file-provider-container" {
                return syncRoot ? "Found in CloudStorage · Verified macOS sync root. Provider availability may change." : "Found in CloudStorage. Provider availability may change."
            }
            return syncRoot ? "Found at a common cloud-folder location · Verified macOS sync root." : "Found at a common cloud-folder location. The name alone does not confirm syncing."
        }
    }

    func isOnVolume(_ mount: String) -> Bool {
        path == mount || path.hasPrefix(mount + "/")
    }

    func availability(unmountedVolumes: Set<String>, unavailableLocations: [String: StoragePickerAvailability]) -> StoragePickerAvailability {
        if unmountedVolumes.contains(where: isOnVolume) { return .disconnected }
        return unavailableLocations[id] ?? .listed
    }

    func explanation(for availability: StoragePickerAvailability) -> String {
        switch (availability, self) {
        case (.listed, _): explanation
        case (.disconnected, _): "Reconnect this disk or choose another location. ebb checks the disk again before scanning."
        case (.missing, .disk): "Reconnect this disk, then refresh locations. ebb will check that it’s the same disk."
        case (.missing, .folder): "Open the folder in Finder when it returns, then refresh locations. ebb will check that it’s the same folder."
        case (.diagnosed(let failure), _): failure.advice
        case (.unavailable, .disk(let disk)) where disk.network:
            "Reconnect to this network location in Finder, then refresh locations."
        case (.unavailable, .disk): "Reconnect this disk or choose another location, then refresh."
        case (.unavailable, .folder): "Check that this folder is available in Finder, then refresh locations."
        }
    }

    func matchesCurrent(_ other: StoragePickerSource) -> Bool {
        switch (self, other) {
        case (.folder(let before), .folder(let after)):
            return before.path == after.path && before.observation == after.observation && other.canScan
        case (.disk(let before), .disk(let after)):
            return before.path == after.path && before.scanIdentity == after.scanIdentity
        default: return false
        }
    }

    func matchesBinding(_ selection: StorageSelection?) -> Bool {
        guard let selection, path == selection.path else { return false }
        switch self {
        case .disk: return rootIdentity == selection.identity
        case .folder: return objectIdentity != nil && objectIdentity == selection.objectIdentity
        }
    }
}
