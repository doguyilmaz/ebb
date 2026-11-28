import EbbCore
import Foundation

struct AppFileInventory {
    let roots: [AppFileNode]
    let removablePaths: Set<String>
    /// Starting choices are narrower than review eligibility. A name-only or
    /// unrecognized association remains available for deliberate selection.
    let initialSelection: Set<String>
    let applicationPaths: Set<String>
    let resetPaths: Set<String>
    let cachePaths: Set<String>
    let personalHistoryPaths: Set<String>
    var ordinarySelection: Set<String> { applicationPaths.union(resetPaths) }
    let bytesByPath: [String: UInt64]

    init(app: InstalledApp) {
        let application = AppFileNode(key: app.path, title: URL(fileURLWithPath: app.path).lastPathComponent, detail: "Application · " + Self.location(of: app.path), symbol: "app.fill", bytes: app.bytes, path: app.path, keptReason: app.apple ? "Included with Apple software" : app.requiresAuthorization ? "Authorization required · remove this bundle in Finder" : nil)
        let shared = Set(app.sharedPaths)
        var groups: [AppFileGroup: [AppFileNode]] = [:]
        var sizes = [app.path: app.bytes]
        for target in app.leftovers where sizes[target.path] == nil {
            let group = AppFileGroup.containing(target.path)
            let reason = app.apple ? "Apple app data · kept" : shared.contains(target.path) ? "Shared app data · kept" : nil
            let node = AppFileNode(key: target.path, title: URL(fileURLWithPath: target.path).lastPathComponent, detail: Self.location(of: target.path), symbol: group.symbol,
                bytes: target.bytes, path: target.path, keptReason: reason, allowsGroupSelection: !group.requiresDeliberateSelection)
            groups[group, default: []].append(node)
            sizes[target.path] = target.bytes
        }
        roots = [application] + AppFileGroup.allCases.compactMap { group in
            guard let files = groups[group], !files.isEmpty else { return nil }
            let sorted = files.sorted { $0.bytes == $1.bytes ? $0.key < $1.key : ($0.bytes ?? 0) > ($1.bytes ?? 0) }
            let kept = sorted.allSatisfy { $0.removablePaths.isEmpty } ? app.apple ? "Apple app data · kept" : "Shared app data · kept" : nil
            return AppFileNode(key: "group:" + group.rawValue, title: group.rawValue, detail: "\(files.count.formatted()) \(files.count == 1 ? "location" : "locations")", symbol: group.symbol, bytes: files.reduce(0) { $0 + ($1.bytes ?? 0) }, keptReason: kept, children: sorted)
        }
        removablePaths = roots.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
        // Saved size inventories carry no per-location discovery evidence.
        applicationPaths = application.removablePaths
        initialSelection = applicationPaths
        personalHistoryPaths = Set((groups[.personalHistory] ?? []).flatMap(\.removablePaths))
        resetPaths = Set(roots.dropFirst().lazy.flatMap(\.groupSelectionPaths))
        cachePaths = Set((groups[.caches] ?? []).lazy.flatMap(\.groupSelectionPaths))
        bytesByPath = sizes
    }

    init(report: ApplicationInspectionReport) {
        var groups: [AppFileGroup: [AppFileNode]] = [:]
        var applications: [AppFileNode] = []
        var sizes: [String: UInt64] = [:]
        for location in report.locations {
            let presentation = InspectedAppFilePresentation(location: location)
            let group = presentation.group
            let reason = location.canSelectForRemoval ? nil : location.reason ?? location.keptBecause ?? "Not fully checked · kept"
            let allowsGroupSelection = location.role == "data" && !group.requiresDeliberateSelection &&
                location.launchAgent == nil && location.nativeHost == nil &&
                (location.relation == "identifier" || location.relation == "documented")
            let node = AppFileNode(key: location.path, title: presentation.title, detail: presentation.detail,
                symbol: location.role == "application" ? "app.fill" : group.symbol, bytes: location.bytes, path: location.path,
                keptReason: reason, evidence: AppFileEvidence(location: location), allowsGroupSelection: allowsGroupSelection)
            if location.role == "application" { applications.append(node) }
            else { groups[group, default: []].append(node) }
            if location.canSelectForRemoval, let bytes = location.bytes {
                sizes[location.path] = bytes
            }
        }
        roots = applications + AppFileGroup.allCases.compactMap { group in
            guard let files = groups[group], !files.isEmpty else { return nil }
            let sorted = files.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
            let bytes: UInt64? = files.allSatisfy { $0.bytes != nil } ? files.reduce(0) { $0 + ($1.bytes ?? 0) } : nil
            let kept = files.allSatisfy { $0.removablePaths.isEmpty } ? "These locations are kept" : nil
            return AppFileNode(key: "group:" + group.rawValue, title: group.rawValue, detail: "\(files.count.formatted()) \(files.count == 1 ? "location" : "locations")", symbol: group.symbol, bytes: bytes, keptReason: kept, children: sorted)
        }
        removablePaths = roots.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
        applicationPaths = Set(applications.flatMap(\.removablePaths)).intersection([report.application.path])
        let reset = Set(roots.dropFirst(applications.count).lazy.flatMap(\.groupSelectionPaths))
        initialSelection = report.applicationMissing ? [] : applicationPaths.union(reset)
        personalHistoryPaths = Set((groups[.personalHistory] ?? []).flatMap(\.removablePaths))
        resetPaths = reset
        cachePaths = Set((groups[.caches] ?? []).lazy.flatMap(\.groupSelectionPaths))
        bytesByPath = sizes
    }

    func bytes(in selection: Set<String>) -> UInt64 {
        selection.intersection(removablePaths).reduce(0) { $0 + (bytesByPath[$1] ?? 0) }
    }

    func contains(_ node: AppFileNode) -> Bool {
        roots.contains { $0 === node || $0.children.contains { $0 === node } }
    }

    func file(at path: String) -> AppFileNode? {
        func matches(_ node: AppFileNode) -> Bool { node.path?.utf8.elementsEqual(path.utf8) == true }
        for root in roots {
            if matches(root) { return root }
            if let file = root.children.first(where: matches) { return file }
        }
        return nil
    }

    func changingSelection(_ selected: Set<String>, file node: AppFileNode, included: Bool) -> Set<String>? {
        guard let path = node.path, node.children.isEmpty, node.removablePaths.contains(path),
              removablePaths.contains(path), contains(node), selected.contains(path) != included else { return nil }
        var next = selected
        if included { next.insert(path) } else { next.remove(path) }
        return next
    }

    private static func location(of path: String) -> String {
        let parent = URL(fileURLWithPath: path).deletingLastPathComponent().path
        if let library = parent.range(of: "/Library", options: .backwards) {
            return String(parent[parent.index(after: library.lowerBound)...])
        }
        return parent
    }
}
