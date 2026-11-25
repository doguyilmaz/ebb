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
            let folders = group.map { ($0.path as NSString).deletingLastPathComponent.split(separator: "/") }
            let first = folders[0]
            var commonStart = first.count
            for path in folders.dropFirst() {
                commonStart = zip(first.prefix(commonStart), path).prefix { $0.0 == $0.1 }.count
            }
            guard folders.contains(where: { $0.count != commonStart }) else { continue }
            // Keep the enclosing folder named when another copy is in its descendant.
            if commonStart > 0, folders.contains(where: { $0.count == commonStart }) {
                commonStart -= 1
            }

            let relative = folders.map { $0.dropFirst(commonStart) }
            let last = relative[0].reversed()
            var commonEnd = last.count
            for path in relative.dropFirst() {
                commonEnd = zip(last.prefix(commonEnd), path.reversed()).prefix { $0.0 == $0.1 }.count
            }
            for (entry, path) in zip(group, relative) {
                guard let index = entry.index else { continue }
                let omit = min(commonEnd - 1, path.count - 2)
                if omit > 0, let finalFolder = path.last {
                    labels[index] = path.dropLast(omit + 1).joined(separator: " › ") + " › … › " + finalFolder
                } else {
                    labels[index] = path.isEmpty ? "/" : path.joined(separator: " › ")
                }
            }
        }
        return labels
    }
}
