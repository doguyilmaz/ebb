import EbbCore
import Foundation

extension EbbStore {
    var supportsFolderDuplicates: Bool { engineCapabilities.contains("independent-folder-duplicates-v1") }
    var supportsFolderDuplicateRemoval: Bool { engineCapabilities.contains("independent-folder-duplicate-removal-v1") }
    var supportsDuplicateCopySelection: Bool { engineCapabilities.contains("duplicate-copy-selection-v1") }
    var duplicateContextRoot: String? { duplicateChoices.independentFolder ?? status?.last?.root }
    var duplicateSearchPath: String? { duplicateChoices.independentFolder ?? duplicateChoices.scope(for: status?.last?.root) ?? status?.last?.root }
    var displayedDuplicates: DuplicatesState? {
        duplicateChoices.independentFolder == nil ? duplicates : folderDuplicateSearch.phase.displayState
    }
    var duplicateSavedLocationIssue: SavedLocationIssue? {
        guard duplicateChoices.independentFolder == nil, let saved = status?.last else { return nil }
        return currentSavedLocationIssue ?? (liveScan.checkingSavedLocation ? .checking(saved.root) : nil)
    }
    var duplicateFolderLocationIssue: SavedLocationIssue? {
        guard duplicateChoices.independentFolderDisconnected, let folder = duplicateChoices.independentFolder else { return nil }
        return .searchFolderUnmounted(folder)
    }
    var duplicateNeedsSubfolder: Bool {
        folderDuplicateSearch.phase.needsSubfolder(at: duplicateChoices.independentFolder)
    }
    var duplicateReferenceSupported: Bool {
        duplicateChoices.independentFolder == nil ? supportsReferenceDuplicates :
            supportsFolderDuplicates && !duplicateChoices.independentFolderDisconnected
    }

    private var duplicateSearchSource: DuplicateSearchSource? {
        if let folder = duplicateChoices.independentFolder { return .folder(folder) }
        return status?.last.map { .disk(id: $0.id, root: $0.root, identity: $0.rootIdentity) }
    }

    func duplicateSearchActions(minimum: Int) -> DuplicateSearchActions {
        guard let path = duplicateSearchPath, let source = duplicateSearchSource, let client else {
            return .init(current: nil, repeatLast: nil, optionsDiffer: false)
        }
        let result = displayedDuplicates?.result
        let selection = DuplicateSearchSelection(path: path, minimum: minimum, reference: duplicateChoices.reference(for: duplicateContextRoot))
        let recorded = result.flatMap(DuplicateSearchSelection.init)
        let folderRevision = duplicateChoices.independentFolder.map { _ in duplicateChoices.resultRevision }
        let current = canSearch(selection, source: source) ? DuplicateSearchCommand(selection: selection, source: source, client: client,
                                                                                     resultRevision: folderRevision) : nil
        let repeatLast = recorded.flatMap { saved in
            canSearch(saved, source: source) ? DuplicateSearchCommand(selection: saved, source: source, client: client,
                resultRevision: duplicateChoices.resultRevision) : nil
        }
        return .init(current: current, repeatLast: repeatLast, optionsDiffer: result != nil && selection != recorded)
    }

    func runDuplicateSearch(_ command: DuplicateSearchCommand) async {
        guard !Task.isCancelled, !working, section == .duplicates, !duplicateChoices.choosingFolder else { return }
        if case .disk = command.source, duplicateSearchSource == command.source, liveScan.checkingSavedLocation { return }
        guard client === command.client, duplicateSearchSource == command.source,
              command.resultRevision.map({ $0 == duplicateChoices.resultRevision }) ?? true,
              canSearch(command.selection, source: command.source) else {
            error = "The search location or result changed. Check the current search options and try again."
            return
        }
        let selection = command.selection
        await findDuplicates(minSize: selection.target.minimumBytes, path: selection.path, referencePath: selection.target.reference)
    }

    private func canSearch(_ selection: DuplicateSearchSelection, source: DuplicateSearchSource) -> Bool {
        if case .disk = source, duplicateSavedLocationIssue != nil { return false }
        if case .folder = source, !supportsFolderDuplicates || duplicateChoices.independentFolderDisconnected || duplicateNeedsSubfolder { return false }
        guard source.contains(selection.path) else { return false }
        guard let reference = selection.target.reference else { return true }
        guard let path = DuplicateSearchScope.pathInScan(reference, root: selection.path) else { return false }
        return duplicateReferenceSupported && !FilePathKey.matches(path, selection.path)
    }

    func useDiskScanForDuplicates() async {
        guard !working, let client, status?.last != nil else { return }
        await folderDuplicateSearch.stop()
        guard self.client === client, !Task.isCancelled, case .idle = folderDuplicateSearch.phase else { return }
        duplicateChoices.independentFolder = nil
        duplicateChoices.scopePath = nil; duplicateChoices.scopeRoot = nil
        duplicateChoices.clearReference()
    }

    func reviewDuplicateMatches(_ result: DuplicateResult, groups: Set<String>, draft: DuplicateReviewDraft) async {
        guard !Task.isCancelled, !working, duplicateChoices.reviewDraft == draft, displayedDuplicates?.result == result,
              staleDuplicateResultTime != result.time, duplicateSavedLocationIssue == nil,
              duplicateFolderLocationIssue == nil else { return }
        let included = groups.subtracting(draft.skippedGroups)
        let selection = result.removalSelection(keeping: draft.keepers, including: included, leaving: draft.leftCopies)
        guard selection.hasTargets else { return }
        guard let expected = DuplicateReviewExpectation(result: result, selection: selection, groups: included) else {
            error = "ebb couldn’t distinguish the selected paths. Check their locations in Finder before making changes."
            return
        }
        if duplicateChoices.independentFolder != nil {
            guard let ready = folderDuplicateSearch.phase.ready, ready.result == result else { return }
            await plan(.init(folderSearch: ready.id, source: "ui", duplicates: selection), duplicateDraft: draft,
                       duplicateExpectation: expected)
        } else {
            await plan(.init(source: "ui", duplicates: selection), duplicateDraft: draft, duplicateExpectation: expected)
        }
    }

    func revealDuplicatePath(_ path: String) {
        guard duplicateSavedLocationIssue == nil, duplicateFolderLocationIssue == nil else { return }
        reveal(path)
    }
}
