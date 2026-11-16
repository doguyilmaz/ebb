import Foundation

enum DuplicateSearchScope {
    static func contains(_ path: String, in root: String) -> Bool {
        func normalized(_ path: String) -> String? {
            guard path.hasPrefix("/"), !path.utf8.contains(0) else { return nil }
            var value = URL(fileURLWithPath: path).standardizedFileURL.path
            for alias in ["/tmp", "/var"] where value == alias || value.hasPrefix(alias + "/") { value = "/private" + value }
            return value
        }
        guard let path = normalized(path), let root = normalized(root) else { return false }
        return path == root || path.hasPrefix(root == "/" ? "/" : root + "/")
    }
}
