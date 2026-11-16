import Foundation

struct FolderBreadcrumb: Identifiable, Equatable {
    let name: String
    let path: String
    var id: String { path }

    @MainActor static func trail(path: String, root: String) -> [Self] {
        guard root.hasPrefix("/"), path.hasPrefix("/") else { return [] }
        let rootPath = URL(fileURLWithPath: root).standardizedFileURL.path
        let current = URL(fileURLWithPath: path).standardizedFileURL.path
        let prefix = rootPath == "/" ? "/" : rootPath + "/"
        guard current == rootPath || current.hasPrefix(prefix) else { return [] }
        var result = [Self(name: DiskFormat.locationName(rootPath), path: rootPath)]
        if current != rootPath {
            var parent = rootPath
            for name in current.dropFirst(prefix.count).split(separator: "/").map(String.init) {
                parent = (parent == "/" ? parent : parent + "/") + name
                result.append(Self(name: name, path: parent))
            }
        }
        return result
    }
}
