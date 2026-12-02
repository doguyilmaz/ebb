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
            for (entry, label) in zip(group, DistinctFileFolders.labels(for: group.map(\.path))) {
                if let index = entry.index { labels[index] = label }
            }
        }
        return labels
    }

    static func keeperLabel(for path: String, alongside items: [PlanItem]) -> String {
        let targets = items.map(\.path).filter { $0.hasPrefix("/") }
        guard path.hasPrefix("/"), let folders = DistinctFileFolders([path] + targets) else { return path }
        return folders.caption(for: path).title + " › " + (path as NSString).lastPathComponent
    }
}
