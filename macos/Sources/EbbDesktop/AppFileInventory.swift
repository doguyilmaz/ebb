import EbbCore
import Foundation

struct AppFileInventory {
    let roots: [AppFileNode]
    let removablePaths: Set<String>
    let dataPaths: Set<String>
    let cachePaths: Set<String>
    let bytesByPath: [String: UInt64]

    init(app: InstalledApp) {
        let application = AppFileNode(key: app.path, title: URL(fileURLWithPath: app.path).lastPathComponent, detail: "Application · " + Self.location(of: app.path), symbol: "app", bytes: app.bytes, path: app.path, keptReason: app.apple ? "Included with Apple software" : app.requiresAuthorization ? "Authorization required · remove this bundle in Finder" : nil)
        let shared = Set(app.sharedPaths)
        var groups: [AppFileGroup: [AppFileNode]] = [:]
        var sizes = [app.path: app.bytes]
        for target in app.leftovers where sizes[target.path] == nil {
            let group = AppFileGroup.containing(target.path)
            let reason = app.apple ? "Apple app data · kept" : shared.contains(target.path) ? "Shared app data · kept" : nil
            let node = AppFileNode(key: target.path, title: URL(fileURLWithPath: target.path).lastPathComponent, detail: Self.location(of: target.path), symbol: group.symbol, bytes: target.bytes, path: target.path, keptReason: reason)
            groups[group, default: []].append(node)
            sizes[target.path] = target.bytes
        }
        roots = [application] + AppFileGroup.allCases.compactMap { group in
            guard let files = groups[group], !files.isEmpty else { return nil }
            let sorted = files.sorted { $0.bytes == $1.bytes ? $0.key < $1.key : $0.bytes > $1.bytes }
            let kept = sorted.allSatisfy { $0.removablePaths.isEmpty } ? app.apple ? "Apple app data · kept" : "Shared app data · kept" : nil
            return AppFileNode(key: "group:" + group.rawValue, title: group.rawValue, detail: "\(files.count.formatted()) \(files.count == 1 ? "location" : "locations")", symbol: group.symbol, bytes: files.reduce(0) { $0 + $1.bytes }, keptReason: kept, children: sorted)
        }
        removablePaths = roots.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
        dataPaths = removablePaths.subtracting([app.path])
        cachePaths = Set((groups[.caches] ?? []).flatMap(\.removablePaths))
        bytesByPath = sizes
    }

    func bytes(in selection: Set<String>) -> UInt64 {
        selection.intersection(removablePaths).reduce(0) { $0 + (bytesByPath[$1] ?? 0) }
    }

    private static func location(of path: String) -> String {
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().path
        if let library = parent.range(of: "/Library", options: .backwards) {
            return String(parent[parent.index(after: library.lowerBound)...])
        }
        return parent
    }
}
