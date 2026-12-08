import Combine
import EbbCore
import Foundation

@MainActor
final class DuplicateChoices: ObservableObject {
    struct GroupHandoff {
        let groupID: String
        let copyPath: String?
    }

    @Published var kept: [String: String] = [:]
    @Published private(set) var skippedGroups: Set<String> = []
    @Published private(set) var leftCopies: [String: Set<String>] = [:]
    @Published private(set) var changedMatches: Set<String> = []
    @Published private(set) var previewChangedMatches: Set<String> = []
    @Published var selectedGroupID: String?
    @Published var compared: [String: String] = [:]
    @Published var filter = ""
    @Published var category: DuplicateFileCategory = .all
    @Published var order: DuplicateMatchOrder = .space
    @Published var scopePath: String?
    @Published var scopeRoot: String?
    @Published private(set) var independentFolderDisconnected = false
    @Published var independentFolder: String? {
        didSet {
            if oldValue != independentFolder {
                independentFolderDisconnected = false
                resetResultChoices()
            }
        }
    }
    @Published var referencePath: String?
    @Published var referenceRoot: String?
    @Published var choosingFolder = false
    // Presentation survives refreshed result trees independently of the draft.
    @Published var comparisonExpanded = false {
        didSet { if !comparisonExpanded && showingExpandedCopies { showingExpandedCopies = false } }
    }
    @Published var showingExpandedCopies = false
    @Published var comparisonCopyScope: DuplicateCopyListScope = .all
    var collapsedGroups: Set<String> = []
    var expandedGroups: Set<String> = []
    var scrollPosition: CGFloat = 0
    var comparisonScrollPositions: [String: [DuplicateCopyListScope: CGFloat]] = [:]
    private var groupHandoff: GroupHandoff?
    private var comparisonReveal: (groupID: String, copyPath: String)?
    private var activeComparison: DuplicateComparisonIndex?
    private var recentWideComparison: DuplicateComparisonIndex?
    private var previewChangedGroupPaths: Set<String> = []
    private(set) var resultRevision = 0
    let previews = DuplicatePreviewCache()
    let resultProjection = DuplicateResultProjectionCache()

    var resultFilter: DuplicateResultFilter { .init(query: filter, category: category, order: order) }
    var reviewDraft: DuplicateReviewDraft {
        .init(revision: resultRevision, filter: resultFilter, keepers: kept, skippedGroups: skippedGroups, leftCopies: leftCopies)
    }

    func markIndependentFolderUnmounted(at mount: String) -> Bool {
        guard let folder = independentFolder, !independentFolderDisconnected,
              DuplicateSearchScope.contains(folder, in: mount) else { return false }
        independentFolderDisconnected = true
        return true
    }

    func chooseIndependentFolder(_ folder: String) {
        if independentFolder == folder {
            if independentFolderDisconnected {
                independentFolderDisconnected = false
                resetResultChoices()
            }
        } else {
            independentFolder = folder
        }
    }

    func resetResultChoices(for result: DuplicateResult? = nil, replacing previous: DuplicateResult? = nil) {
        let carry = carriedMatches(from: previous, to: result)
        resultRevision &+= 1
        groupHandoff = nil
        comparisonReveal = nil
        activeComparison = nil
        recentWideComparison = nil
        let kept = kept.filter { carry.unchanged.contains($0.key) }
        if self.kept != kept { self.kept = kept }
        let skipped = skippedGroups.intersection(carry.unchanged).union(carry.changed)
        if skippedGroups != skipped { skippedGroups = skipped }
        let left = leftCopies.filter { carry.unchanged.contains($0.key) }
        if leftCopies != left { leftCopies = left }
        let compared = compared.filter { carry.unchanged.contains($0.key) }
        if self.compared != compared { self.compared = compared }
        let changed = changedMatches.intersection(carry.unchanged).union(carry.changed)
        if changedMatches != changed { changedMatches = changed }
        if !previewChangedMatches.isEmpty {
            previewChangedGroupPaths.removeAll()
            previewChangedMatches.removeAll()
        }
        if showingExpandedCopies { showingExpandedCopies = false }
        if comparisonCopyScope != .all { comparisonCopyScope = .all }
        comparisonScrollPositions.removeAll()
        if !collapsedGroups.isEmpty || !expandedGroups.isEmpty {
            let groupIDs = Set(result?.groups.map(\.id) ?? [])
            collapsedGroups.formIntersection(groupIDs)
            expandedGroups.formIntersection(groupIDs)
        }
        previews.replaceExactResult(previous, with: result)
        resultProjection.clear()
    }

    private func carriedMatches(from previous: DuplicateResult?, to result: DuplicateResult?) -> (unchanged: Set<String>, changed: Set<String>) {
        guard let previous, let result, FilePathKey.matches(previous.root, result.root), FilePathKey.matches(previous.referencePath, result.referencePath),
              previous.minSize == result.minSize, previous.verification == result.verification,
              let verification = result.verification, ["stable-files-v1", "owned-folder-v1"].contains(verification)
        else { return ([], []) }
        let edited = Set(kept.keys).union(skippedGroups).union(leftCopies.keys)
        let relevant = edited.union(compared.keys)
        guard !relevant.isEmpty else { return ([], []) }

        var prior: [String: DuplicateGroup] = [:]
        var editedPaths: Set<String> = []
        for group in previous.groups where relevant.contains(group.id) {
            prior[group.id] = group
            if edited.contains(group.id) { editedPaths.formUnion(group.copies.lazy.map(\.path)) }
        }
        var unchanged: Set<String> = []
        var changed: Set<String> = []
        for group in result.groups {
            if let old = prior[group.id], let hash = old.contentHash, !hash.isEmpty,
               group.contentHash == hash, group.size == old.size, group.copies.count == old.copies.count,
               zip(group.copies, old.copies).allSatisfy({ $0.path.utf8.elementsEqual($1.path.utf8) && $0.stamp != nil && $0.stamp == $1.stamp }) {
                unchanged.insert(group.id)
            } else if group.copies.contains(where: { editedPaths.contains($0.path) }) {
                // A changed match that touches a prior choice needs deliberate inclusion.
                changed.insert(group.id)
            }
        }
        return (unchanged, changed)
    }

    func focus(_ group: DuplicateGroup, copy: String? = nil) {
        if selectedGroupID != group.id { selectedGroupID = group.id }
        if let copy { compare(copy, in: group) }
    }

    func visibleMatchIndex(in matches: [DuplicateGroup]) -> Int? {
        guard !matches.isEmpty else { return nil }
        guard let selectedGroupID else { return 0 }
        return resultProjection.position(of: selectedGroupID, in: matches) ?? 0
    }

    func handoffToGroups(_ matches: [DuplicateGroup], filterHits: [String: DuplicateFilterHit] = [:], revision: Int) {
        guard revision == resultRevision else { return }
        groupHandoff = nil
        comparisonReveal = nil
        guard let index = visibleMatchIndex(in: matches) else { return }
        let group = matches[index]
        groupHandoff = .init(groupID: group.id, copyPath: comparison(in: group, filterHit: filterHits[group.id])?.path)
        focus(group)
    }

    func takeGroupHandoff() -> GroupHandoff? {
        defer { groupHandoff = nil }
        return groupHandoff
    }

    func requestComparisonReveal(in group: DuplicateGroup, revision: Int, filterHit: DuplicateFilterHit? = nil) {
        guard revision == resultRevision else { return }
        comparisonReveal = comparison(in: group, filterHit: filterHit).map { (group.id, $0.path) }
    }

    func takeComparisonReveal(for groupID: String?) -> String? {
        defer { comparisonReveal = nil }
        guard let comparisonReveal, comparisonReveal.groupID == groupID else { return nil }
        return comparisonReveal.copyPath
    }

    func locateComparisonInAllCopies(in group: DuplicateGroup, revision: Int, filterHit: DuplicateFilterHit?) {
        guard revision == resultRevision else { return }
        requestComparisonReveal(in: group, revision: revision, filterHit: filterHit)
        comparisonCopyScope = .all
    }

    func include(_ included: Bool, group: DuplicateGroup, revision: Int) {
        let wasIncluded = !skippedGroups.contains(group.id)
        guard resultRevision == revision, wasIncluded != included, !previewChangedMatches.contains(group.id) else { return }
        if included {
            skippedGroups.remove(group.id)
            if changedMatches.contains(group.id) { changedMatches.remove(group.id) }
        }
        else { skippedGroups.insert(group.id) }
        focus(group)
    }

    func markPreviewChanged(in group: DuplicateGroup, revision: Int) {
        guard revision == resultRevision, !previewChangedMatches.contains(group.id) else { return }
        previewChangedGroupPaths.formUnion(group.copies.lazy.map(\.path))
        skippedGroups.insert(group.id)
        previewChangedMatches.insert(group.id)
    }

    func previewInvalidatedReview(_ plan: Plan) -> Bool {
        !previewChangedGroupPaths.isEmpty && plan.duplicateKeepPaths.contains(where: previewChangedGroupPaths.contains)
    }

    func includeCopy(_ included: Bool, path: String, in group: DuplicateGroup, revision: Int) {
        guard resultRevision == revision, !needsLocationCheck(for: group), !skippedGroups.contains(group.id) else { return }
        let index = comparisonIndex(for: group)
        guard let offset = index.recordedOffset(of: path), offset != index.keeperOffset(preferred: kept[group.id]) else { return }
        var leaving = leftCopies[group.id] ?? []
        if included {
            guard leaving.remove(path) != nil else { return }
        } else {
            guard leaving.insert(path).inserted else { return }
        }
        leftCopies[group.id] = leaving.isEmpty ? nil : leaving
    }

    func scope(for root: String?) -> String? { FilePathKey.matches(root, scopeRoot) ? scopePath : nil }
    func reference(for root: String?) -> String? { FilePathKey.matches(root, referenceRoot) ? referencePath : nil }
    func clearReference() { referencePath = nil; referenceRoot = nil }
    func keep(_ path: String, in group: DuplicateGroup, filterHit: DuplicateFilterHit? = nil) {
        guard !needsLocationCheck(for: group), !previewChangedMatches.contains(group.id) else { return }
        let index = comparisonIndex(for: group)
        guard index.recordedOffset(of: path) != nil else { return }
        let previousKeeper = index.keeperOffset(preferred: kept[group.id]).map { group.copies[$0].path }
        if comparison(in: group, filterHit: filterHit)?.path == path {
            compared[group.id] = previousKeeper
        }
        selectedGroupID = group.id
        kept[group.id] = path
    }

    func compare(_ path: String, in group: DuplicateGroup) {
        guard compared[group.id] != path else { return }
        let index = comparisonIndex(for: group)
        guard let offset = index.recordedOffset(of: path), offset != index.keeperOffset(preferred: kept[group.id]) else { return }
        compared[group.id] = path
    }

    func copyOffset(of path: String, in group: DuplicateGroup) -> Int? {
        comparisonIndex(for: group).offset(of: path)
    }

    func comparisonSavings(in group: DuplicateGroup) -> UInt64 {
        comparisonIndex(for: group).recoverableBytes(keeping: kept[group.id], leaving: leftCopies[group.id] ?? [])
    }

    func comparison(in group: DuplicateGroup, keeping currentKeeper: String? = nil,
                    comparing currentComparisons: [String: String]? = nil, filterHit: DuplicateFilterHit? = nil) -> DuplicateCopy? {
        let index = comparisonIndex(for: group)
        let keeper = currentKeeper ?? index.keeperOffset(preferred: kept[group.id]).map { group.copies[$0].path }
        return comparisonOffset(in: index, keeping: keeper,
            preferred: (currentComparisons ?? compared)[group.id], filterHit: filterHit).map { group.copies[$0] }
    }

    func comparisonPair(in group: DuplicateGroup, filterHit: DuplicateFilterHit? = nil) -> DuplicateComparisonPair? {
        let index = comparisonIndex(for: group)
        guard let keptIndex = index.keeperOffset(preferred: kept[group.id]),
              let comparedIndex = comparisonOffset(in: index, keeping: group.copies[keptIndex].path,
                  preferred: compared[group.id], filterHit: filterHit) else { return nil }
        return DuplicateComparisonPair(copies: group.copies, keptIndex: keptIndex, comparedIndex: comparedIndex)
    }

    func stepComparison(in group: DuplicateGroup, forward: Bool, revision: Int, filterHit: DuplicateFilterHit? = nil) {
        guard revision == resultRevision, let pair = comparisonPair(in: group, filterHit: filterHit),
              let path = forward ? pair.nextPath : pair.previousPath else { return }
        chooseComparison(path, in: group, revision: revision)
    }

    func chooseComparison(_ path: String, in group: DuplicateGroup, revision: Int) {
        guard revision == resultRevision, !needsLocationCheck(for: group) else { return }
        let index = comparisonIndex(for: group)
        guard let offset = index.recordedOffset(of: path),
              offset != index.keeperOffset(preferred: kept[group.id]) else { return }
        comparisonReveal = (group.id, path)
        focus(group, copy: path)
    }

    func followFilter(in group: DuplicateGroup, revision: Int, filterHit: DuplicateFilterHit? = nil) {
        guard revision == resultRevision else { return }
        if compared[group.id] != nil { compared.removeValue(forKey: group.id) }
        focus(group)
        requestComparisonReveal(in: group, revision: revision, filterHit: filterHit)
    }

    func needsLocationCheck(for group: DuplicateGroup) -> Bool {
        resultProjection.needsLocationCheck(for: group) ?? comparisonIndex(for: group).hasIndistinguishablePaths
    }

    func comparisonIndex(for group: DuplicateGroup) -> DuplicateComparisonIndex {
        if let activeComparison, activeComparison.group == group { return activeComparison }
        if let recentWideComparison, recentWideComparison.group == group {
            activeComparison = recentWideComparison
            return recentWideComparison
        }
        let index = DuplicateComparisonIndex(group)
        activeComparison = index
        if group.copies.count > DuplicateComparisonIndex.linearLookupLimit {
            recentWideComparison = group.copies.count <= 16_384 ? index : nil
        }
        return index
    }

    private func comparisonOffset(in index: DuplicateComparisonIndex, keeping keeper: String?, preferred: String?,
                                  filterHit: DuplicateFilterHit?) -> Int? {
        if let path = preferred, path != keeper, let offset = index.offset(of: path) {
            return offset
        }
        if let matchingPath = filterHit?.comparisonPath(keeping: keeper),
           let offset = index.offset(of: matchingPath) {
            return offset
        }
        return index.group.copies.firstIndex { $0.path != keeper }
    }
}
