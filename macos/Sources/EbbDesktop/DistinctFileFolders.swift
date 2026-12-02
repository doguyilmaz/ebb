struct DistinctFileFolders {
    struct Caption {
        let title: String
        let compact: String?
    }

    private let commonStart: Int
    private let commonEnd: Int
    private let repeatedBranches: Set<Substring>

    init?<Paths: Collection>(_ paths: Paths) where Paths.Element == String {
        self.init(folders: paths.map(Self.folder))
    }

    private init?(folders: [[Substring]]) {
        guard let first = folders.first else { return nil }
        var commonStart = first.count
        var commonEnd = first.count
        var shortest = first.count
        for folder in folders.dropFirst() {
            shortest = min(shortest, folder.count)
            commonStart = min(commonStart, shortest)
            commonEnd = min(commonEnd, shortest)
            for i in 0..<commonStart where first[i] != folder[i] {
                commonStart = i
                break
            }
            for i in 0..<commonEnd where first[first.count - 1 - i] != folder[folder.count - 1 - i] {
                commonEnd = i
                break
            }
        }
        guard folders.contains(where: { $0.count != commonStart }) else { return nil }
        // Keep the enclosing folder named when another copy is in its descendant.
        if commonStart > 0, folders.contains(where: { $0.count == commonStart }) {
            commonStart -= 1
        }

        self.commonStart = commonStart
        self.commonEnd = min(commonEnd, shortest - commonStart)
        var seen = Set<Substring>()
        var repeated = Set<Substring>()
        for folder in folders where folder.count > commonStart {
            let branch = folder[commonStart]
            if !seen.insert(branch).inserted { repeated.insert(branch) }
        }
        repeatedBranches = repeated
    }

    static func labels(for paths: [String]) -> [String] {
        let folders = paths.map(Self.folder)
        guard let context = Self(folders: folders) else { return [] }
        return folders.map { context.caption(folder: $0).title }
    }

    func caption(for path: String) -> Caption {
        caption(folder: Self.folder(path))
    }

    private func caption(folder components: [Substring]) -> Caption {
        let folder = components.dropFirst(commonStart)
        let branch = folder.first.flatMap { repeatedBranches.contains($0) ? nil : String($0) }
        let omit = min(commonEnd - 1, folder.count - 2)
        let title: String
        if omit > 0, let finalFolder = folder.last {
            title = folder.dropLast(omit + 1).joined(separator: " › ") + " › … › " + finalFolder
        } else {
            title = folder.isEmpty ? "/" : folder.joined(separator: " › ")
        }
        return Caption(title: title, compact: branch)
    }

    private static func folder(_ path: String) -> [Substring] {
        // A POSIX slash remains a separator even before a combining character.
        path.utf8.split(separator: 0x2F).dropLast().map { path[$0.startIndex..<$0.endIndex] }
    }
}
