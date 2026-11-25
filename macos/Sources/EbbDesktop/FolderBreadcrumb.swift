import Foundation

struct FolderBreadcrumb: Identifiable, Equatable {
    let name: String
    let path: String
    var id: String { path }

    @MainActor static func parent(path: String, root: String) -> String? {
        trail(path: path, root: root).dropLast().last?.path
    }

    @MainActor static func trail(path: String, root: String) -> [Self] {
        guard let rootPath = lexicalPath(root), let current = lexicalPath(path) else { return [] }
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

    // These are service paths. URL standardization can consult the local disk
    // and rewrite an existing /private/tmp path to /tmp, which changes the
    // navigation target and may fall outside the service's recorded scan root.
    private static func lexicalPath(_ value: String) -> String? {
        guard value.hasPrefix("/"), !value.contains("\0") else { return nil }
        var components: [Substring] = []
        for component in value.split(separator: "/") {
            if component == "." { continue }
            if component == ".." {
                guard !components.isEmpty else { return nil }
                components.removeLast()
            } else { components.append(component) }
        }
        return "/" + components.joined(separator: "/")
    }
}
