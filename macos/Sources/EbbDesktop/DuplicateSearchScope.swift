import Foundation

enum DuplicateSearchScope {
    static func contains(_ path: String, in root: String) -> Bool {
        pathInScan(path, root: root) != nil
    }

    /// NSOpenPanel can return /private/tmp for a scan recorded as /tmp.
    /// Preserve the engine's root spelling; arbitrary symlinks are not resolved.
    /// This translation is presentation only, never authority to read or remove.
    static func pathInScan(_ selected: String, root: String) -> String? {
        guard let path = normalized(selected), let normalizedRoot = normalized(root) else { return nil }
        if path == normalizedRoot { return root }
        let prefix = normalizedRoot == "/" ? "/" : normalizedRoot + "/"
        guard path.hasPrefix(prefix) else { return nil }
        let relative = path.dropFirst(prefix.count)
        var rootPrefix = root
        while rootPrefix.hasSuffix("/") { rootPrefix.removeLast() }
        return rootPrefix + "/" + relative
    }

    private static func normalized(_ path: String) -> String? {
        guard path.hasPrefix("/"), !path.utf8.contains(0) else { return nil }
        var value = URL(fileURLWithPath: path).standardizedFileURL.path
        for alias in ["/tmp", "/var"] where value == alias || value.hasPrefix(alias + "/") { value = "/private" + value }
        return value
    }
}
