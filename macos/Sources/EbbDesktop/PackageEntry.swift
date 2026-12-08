import EbbCore
import Foundation

struct PackageEntry: Identifiable, Equatable {
    let name: String
    let bytes: UInt64
    let copies: Int?
    let versions: [String]
    let projects: [String]
    let isCache: Bool
    var id: String { (isCache ? "cache:" : "project:") + name }
    var kind: String { isCache ? "Bun cache" : "Project dependency" }
    var detail: String {
        let location = copies.map { "\($0.formatted()) \($0 == 1 ? "copy" : "copies")" } ?? "Bun cache"
        return location + " · " + (versions.isEmpty ? "Version unavailable" : "\(versions.count.formatted()) \(versions.count == 1 ? "version" : "versions")")
    }
    init(_ package: ProjectPackage) {
        name = package.name; bytes = package.bytes; copies = package.copies
        versions = package.versions ?? []
        var seen: Set<String> = []
        projects = package.projects.filter { seen.insert($0).inserted }; isCache = false
    }
    init(_ cached: CachedPackage) {
        name = cached.name; bytes = cached.bytes; copies = nil
        versions = cached.versions ?? []; projects = []; isCache = true
    }
    func matches(_ query: String) -> Bool {
        query.isEmpty || name.localizedStandardContains(query) || versions.contains { $0.localizedStandardContains(query) } || projects.contains { $0.localizedStandardContains(query) }
    }
}
