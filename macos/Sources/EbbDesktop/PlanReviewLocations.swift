import EbbCore
import Foundation

enum PlanReviewLocations {
    static func labels(for items: [PlanItem], keeping keptPaths: [String]) -> [Int: String] {
        guard !items.isEmpty, items.count > 1 || !keptPaths.isEmpty else { return [:] }
        var groups: [String: [(index: Int?, path: String)]] = [:]
        for index in items.indices {
            let item = items[index]
            guard item.path.hasPrefix("/") else { continue }
            let name = (item.path as NSString).lastPathComponent
            // A contextual title needs its full path, including the leaf name.
            if item.appContext != nil, PlanItemPresentation(item: item).title != name { continue }
            groups[name, default: []].append((index, item.path))
        }
        for path in keptPaths where path.hasPrefix("/") {
            let name = (path as NSString).lastPathComponent
            if groups[name] != nil { groups[name]?.append((nil, path)) }
        }

        var labels: [Int: String] = [:]
        for group in groups.values where group.count > 1 {
            for (entry, label) in zip(group, distinctFolders(for: group.map(\.path))) {
                if let index = entry.index { labels[index] = label }
            }
        }
        return labels
    }

    static func keeperLabel(for path: String, alongside items: [PlanItem]) -> String {
        let targets = items.map(\.path).filter { $0.hasPrefix("/") }
        guard path.hasPrefix("/"), let folder = distinctFolders(for: [path] + targets).first else { return path }
        return folder + " › " + (path as NSString).lastPathComponent
    }

    private static func distinctFolders(for paths: [String]) -> [String] {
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
        let last = relative[0].reversed()
        var commonEnd = last.count
        for folder in relative.dropFirst() {
            commonEnd = zip(last.prefix(commonEnd), folder.reversed()).prefix { $0.0 == $0.1 }.count
        }
        return relative.map { folder in
            let omit = min(commonEnd - 1, folder.count - 2)
            if omit > 0, let finalFolder = folder.last {
                return folder.dropLast(omit + 1).joined(separator: " › ") + " › … › " + finalFolder
            }
            return folder.isEmpty ? "/" : folder.joined(separator: " › ")
        }
    }
}
