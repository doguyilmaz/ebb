import Foundation

enum DuplicateSearchScope {
    static func contains(_ path: String, in root: String) -> Bool {
        pathInScan(path, root: root) != nil
    }

    /// NSOpenPanel can return /private/tmp for a scan recorded as /tmp.
    /// Preserve the engine's root spelling; arbitrary symlinks are not resolved.
    /// This translation is presentation only, never authority to read or remove.
    static func pathInScan(_ selected: String, root: String) -> String? {
        FolderBreadcrumb.recordedPath(selected, root: root)
    }
}
