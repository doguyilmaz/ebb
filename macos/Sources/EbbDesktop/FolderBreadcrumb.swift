import Foundation

struct FolderBreadcrumb: Identifiable, Equatable {
    let name: String
    let path: String
    var id: FilePathKey { .init(path: path) }

    static func recordedPath(_ path: String, root: String) -> String? {
        guard let root = lexicalPath(root), let path = lexicalPath(path) else { return nil }
        let prefix = root == "/" ? "/" : root + "/"
        if FilePathKey.matches(path, root) || path.utf8.starts(with: prefix.utf8) { return path }

        let recorded = privateSystemPath(root), requested = privateSystemPath(path)
        if FilePathKey.matches(requested, recorded) { return root }
        let systemPrefix = recorded + "/"
        guard requested.utf8.starts(with: systemPrefix.utf8) else { return nil }
        return prefix + String(decoding: requested.utf8.dropFirst(systemPrefix.utf8.count), as: UTF8.self)
    }

    private static func privateSystemPath(_ path: String) -> String {
        switch String(decoding: path.utf8.dropFirst().prefix(while: { $0 != 47 }), as: UTF8.self) {
        case "etc", "tmp", "var": return "/private" + path
        default: return path
        }
    }

    @MainActor static func parent(path: String, root: String) -> String? {
        trail(path: path, root: root).dropLast().last?.path
    }

    static func branch(containing path: String, under root: String) -> String? {
        guard let root = lexicalPath(root), let path = lexicalPath(path), !FilePathKey.matches(path, root) else { return nil }
        let prefix = root == "/" ? "/" : root + "/"
        guard path.utf8.starts(with: prefix.utf8) else { return nil }
        let first = path.utf8.dropFirst(prefix.utf8.count).prefix { $0 != 47 }
        return prefix + String(decoding: first, as: UTF8.self)
    }

    @MainActor static func trail(path: String, root: String) -> [Self] {
        guard let rootPath = lexicalPath(root), let current = lexicalPath(path) else { return [] }
        let prefix = rootPath == "/" ? "/" : rootPath + "/"
        guard FilePathKey.matches(current, rootPath) || current.utf8.starts(with: prefix.utf8) else { return [] }
        var result = [Self(name: DiskFormat.locationName(rootPath), path: rootPath)]
        if !FilePathKey.matches(current, rootPath) {
            var parent = rootPath
            for bytes in current.utf8.dropFirst(prefix.utf8.count).split(separator: 47) {
                let name = String(decoding: bytes, as: UTF8.self)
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
        guard value.utf8.first == 47, !value.utf8.contains(0) else { return nil }
        var components: [String] = []
        for bytes in value.utf8.split(separator: 47) {
            let component = String(decoding: bytes, as: UTF8.self)
            if component == "." { continue }
            if component == ".." {
                guard !components.isEmpty else { return nil }
                components.removeLast()
            } else { components.append(component) }
        }
        return "/" + components.joined(separator: "/")
    }
}
