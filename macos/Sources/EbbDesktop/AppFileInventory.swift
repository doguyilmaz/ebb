import EbbCore
import Foundation

final class AppFileInventory {
    @MainActor private var lastFilter: (filter: AppFileFilter, selection: Set<String>, result: AppFileFilter.Result)?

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
    let protectedCount: Int
    let bytesByPath: [String: UInt64]

    init(app: InstalledApp) {
        let bundle = URL(fileURLWithPath: app.path, isDirectory: true)
        var seen: Set<String> = [app.path]
        var ambiguous = Set<String>()
        for target in app.leftovers {
            let (inserted, first) = seen.insert(target.path)
            if !inserted, !FilePathKey.matches(first, target.path) { ambiguous.insert(target.path) }
        }
        let ambiguousReason = "The scan recorded multiple spellings of this path. These files stay on your Mac."
        let application = AppFileNode(key: app.path, title: bundle.lastPathComponent, detail: "Application · " + Self.location(parent: bundle.deletingLastPathComponent().path), symbol: "app.fill", bytes: app.bytes, path: app.path, keptReason: app.bundleKeptReason ?? (ambiguous.contains(app.path) ? ambiguousReason : nil))
        let shared = Set(app.sharedPaths)
        let bundleName = bundle.deletingPathExtension().lastPathComponent
        let names = Set([app.name.lowercased(), bundleName.lowercased()])
        let identifier = app.bundleId.lowercased()
        var groups: [AppFileGroup: [AppFileNode]] = [:]
        var sizes = [app.path: app.bytes]
        var listed = FilePathSet([app.path]).keys
        for target in app.leftovers where listed.insert(FilePathKey(path: target.path)).inserted {
            let url = URL(fileURLWithPath: target.path, isDirectory: false)
            let group = AppFileGroup.containing(url)
            let reason = app.keptReason(for: target, shared: shared) ?? (ambiguous.contains(target.path) ? ambiguousReason : nil)
            let leaf = url.lastPathComponent.lowercased()
            let parent = url.deletingLastPathComponent()
            // The saved scanner admits display-name matches in these three Library directories.
            let nameOnly = names.contains(leaf) && leaf != identifier &&
                !(identifier.split(separator: ".").count >= 3 && leaf.hasPrefix(identifier + ".")) &&
                ["Application Support", "Caches", "Logs"].contains(parent.lastPathComponent) &&
                parent.deletingLastPathComponent().lastPathComponent == "Library"
            let node = AppFileNode(key: target.path, title: url.lastPathComponent, detail: Self.location(parent: parent.path), symbol: group.symbol,
                bytes: target.bytes, path: target.path, keptReason: reason, evidence: .init(savedNameMatch: nameOnly),
                allowsGroupSelection: !group.requiresDeliberateSelection && !nameOnly)
            groups[group, default: []].append(node)
            sizes[target.path] = target.bytes
        }
        roots = [application] + AppFileGroup.allCases.compactMap { group in
            guard let files = groups[group], !files.isEmpty else { return nil }
            let sorted = files.sorted { $0.bytes == $1.bytes ? $0.key < $1.key : ($0.bytes ?? 0) > ($1.bytes ?? 0) }
            let kept = sorted.allSatisfy { $0.removablePaths.isEmpty } ? "These locations are kept" : nil
            return AppFileNode(key: "group:" + group.rawValue, title: group.rawValue, detail: "\(files.count.formatted()) \(files.count == 1 ? "location" : "locations")", symbol: group.symbol, bytes: files.reduce(UInt64.zero) { $0.addingBytes($1.bytes ?? 0) }, keptReason: kept, children: sorted)
        }
        removablePaths = roots.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
        protectedCount = listed.count - removablePaths.count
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
        var protected = 0
        for location in report.locations {
            if !location.canSelectForRemoval { protected += 1 }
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
            let bytes: UInt64? = files.allSatisfy { $0.bytes != nil } ? files.reduce(UInt64.zero) { $0.addingBytes($1.bytes ?? 0) } : nil
            let kept = files.allSatisfy { $0.removablePaths.isEmpty } ? "These locations are kept" : nil
            return AppFileNode(key: "group:" + group.rawValue, title: group.rawValue, detail: "\(files.count.formatted()) \(files.count == 1 ? "location" : "locations")", symbol: group.symbol, bytes: bytes, keptReason: kept, children: sorted)
        }
        removablePaths = roots.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
        protectedCount = protected
        applicationPaths = Set(applications.flatMap(\.removablePaths)).intersection([report.application.path])
        let reset = Set(roots.dropFirst(applications.count).lazy.flatMap(\.groupSelectionPaths))
        initialSelection = report.applicationMissing ? [] : applicationPaths
        personalHistoryPaths = Set((groups[.personalHistory] ?? []).flatMap(\.removablePaths))
        resetPaths = reset
        cachePaths = Set((groups[.caches] ?? []).lazy.flatMap(\.groupSelectionPaths))
        bytesByPath = sizes
    }

    @MainActor
    func files(matching filter: AppFileFilter, selection: Set<String>) -> AppFileFilter.Result {
        guard filter.isActive else { return .init(roots: roots, removablePaths: removablePaths) }
        // Only the Selected scope changes its rows when a checkbox changes.
        let relevantSelection: Set<String> = filter.scope == .selected ? selection : []
        if let lastFilter, lastFilter.filter == filter, lastFilter.selection == relevantSelection {
            return lastFilter.result
        }
        let matches = filter.filteredRoots(in: self, selection: relevantSelection)
        let visible = matches.reduce(into: Set<String>()) { $0.formUnion($1.removablePaths) }
        let result = AppFileFilter.Result(roots: matches, removablePaths: visible)
        lastFilter = (filter, relevantSelection, result)
        return result
    }

    func bytes(in selection: Set<String>) -> UInt64 {
        selection.reduce(0) { total, path in
            removablePaths.contains(path) ? total.addingBytes(bytesByPath[path] ?? 0) : total
        }
    }

    func measuredBytes(in paths: Set<String>) -> UInt64? {
        var total: UInt64 = 0
        for path in paths {
            guard let bytes = bytesByPath[path] else { return nil }
            let sum = total.addingReportingOverflow(bytes)
            guard !sum.overflow else { return nil }
            total = sum.partialValue
        }
        return total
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

    private static func location(parent: String) -> String {
        if let library = parent.range(of: "/Library", options: .backwards) {
            return String(parent[parent.index(after: library.lowerBound)...])
        }
        return parent
    }
}

extension InstalledApp {
    var bundleKeptReason: String? {
        if apple { return "Included with Apple software" }
        if let cleanupProtection { return cleanupProtection.explanation }
        return requiresAuthorization ? "Authorization required · remove this bundle in Finder" : nil
    }

    func keptReason(for target: Target, shared: Set<String>) -> String? {
        if apple { return "Apple app data · kept" }
        if let protection = target.cleanupProtection { return protection.explanation }
        return shared.contains(target.path) ? "Shared app data · kept" : nil
    }

    func sameSavedInstallation(as earlier: InstalledApp) -> Bool {
        path.utf8.elementsEqual(earlier.path.utf8) && bundleId.utf8.elementsEqual(earlier.bundleId.utf8)
            && executable.utf8.elementsEqual(earlier.executable.utf8)
    }
}

extension Set where Element == String {
    /// Swift strings can compare equal while spelling different filesystem paths.
    func containsExactPath(_ path: String) -> Bool {
        guard let index = firstIndex(of: path) else { return false }
        return self[index].utf8.elementsEqual(path.utf8)
    }
}
