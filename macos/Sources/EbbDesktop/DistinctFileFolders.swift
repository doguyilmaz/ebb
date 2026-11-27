import Foundation

enum DistinctFileFolders {
    struct Caption {
        let title: String
        let compact: String?
    }

    static func labels(for paths: [String]) -> [String] {
        captions(for: paths).map(\.title)
    }

    static func captions(for paths: [String]) -> [Caption] {
        let folders = paths.map { ($0 as NSString).deletingLastPathComponent.split(separator: "/") }
        guard let first = folders.first else { return [] }
        var commonStart = first.count
        for folder in folders.dropFirst() {
            commonStart = zip(first.prefix(commonStart), folder).prefix { $0.0 == $0.1 }.count
        }
        guard folders.contains(where: { $0.count != commonStart }) else { return [] }
        // Keep the enclosing folder named when another copy is in its descendant.
        if commonStart > 0, folders.contains(where: { $0.count == commonStart }) {
            commonStart -= 1
        }

        let relative = folders.map { $0.dropFirst(commonStart) }
        let branchCounts = relative.reduce(into: [Substring: Int]()) { counts, folder in
            if let branch = folder.first { counts[branch, default: 0] += 1 }
        }
        let last = relative[0].reversed()
        var commonEnd = last.count
        for folder in relative.dropFirst() {
            commonEnd = zip(last.prefix(commonEnd), folder.reversed()).prefix { $0.0 == $0.1 }.count
        }
        return relative.map { folder in
            let branch = folder.first.flatMap { branchCounts[$0] == 1 ? String($0) : nil }
            let omit = min(commonEnd - 1, folder.count - 2)
            let title: String
            if omit > 0, let finalFolder = folder.last {
                title = folder.dropLast(omit + 1).joined(separator: " › ") + " › … › " + finalFolder
            } else {
                title = folder.isEmpty ? "/" : folder.joined(separator: " › ")
            }
            return Caption(title: title, compact: branch)
        }
    }
}
