import EbbCore

struct HistoryScanSource: Hashable {
    let root: String
    let identity: String?

    init(_ snapshot: Meta) {
        root = snapshot.root
        identity = snapshot.rootIdentity.flatMap { $0.isEmpty ? nil : $0 }
    }

    func contains(_ snapshot: Meta) -> Bool { self == Self(snapshot) }

    func containsFolder(_ path: String) -> Bool {
        let prefix = root == "/" ? "/" : root + "/"
        guard path.utf8.count > prefix.utf8.count, path.utf8.starts(with: prefix.utf8), !path.utf8.contains(0) else { return false }
        // Keep the spelling recorded by the scanner. Foundation can rewrite
        // /private/tmp to /tmp even when the supplied path is already clean.
        let components = path.utf8.dropFirst(prefix.utf8.count).split(separator: 0x2F, omittingEmptySubsequences: false)
        return components.allSatisfy { !$0.isEmpty && !$0.elementsEqual(".".utf8) && !$0.elementsEqual("..".utf8) }
    }

    @MainActor
    static func options(in history: [Meta]) -> [(source: Self, label: String)] {
        var latest: [Self: Meta] = [:]
        for snapshot in history {
            let source = Self(snapshot)
            if latest[source] == nil { latest[source] = snapshot }
        }
        let roots = Dictionary(grouping: latest.keys, by: \.root)
        let names = Dictionary(grouping: roots.keys, by: DiskFormat.locationName)
        return latest.sorted {
            if $0.key.root != $1.key.root { return $0.key.root < $1.key.root }
            return $0.value.id > $1.value.id
        }.map { source, snapshot in
            let name = DiskFormat.locationName(source.root)
            var label = names[name]?.count == 1 ? name : source.root
            if roots[source.root]?.count != 1 {
                label += " · " + (source.identity == nil ? "identity not recorded" : DiskFormat.dateWithSeconds(snapshot.time))
            }
            return (source, label)
        }
    }
}
