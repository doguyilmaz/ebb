import EbbCore
import EbbRuntime
import Foundation

extension EbbStore {
    var supportsVisualExactSearch: Bool {
        supportsFolderDuplicates && engineCapabilities.contains("verified-folder-reference-v1")
    }

    func visualExactSearch() -> VisualExactSearch? {
        guard section == .duplicates, duplicateMode != .exact, supportsVisualExactSearch, client != nil,
              !working, reviewPlan == nil else { return nil }
        let choices = duplicateMode == .pdfs ? pdfChoices : imageChoices
        let owner = duplicateMode == .pdfs ? pdfSearch : imageSearch
        guard !choices.choosing, case .ready(let result) = owner.phase, owner.canLoadPreviews(for: result.id),
              choices.folder == result.summary.root, choices.reference == result.comparison.reference.path,
              result.comparison.reference.stamp != nil else { return nil }
        let projection = choices.projection(for: result)
        let candidate = projection.selectedIndex(for: choices.selectedPath).map { projection.rows[$0].candidate }
        return VisualExactSearch(resultID: result.id, mode: duplicateMode, folder: result.summary.root,
            reference: result.comparison.reference, candidate: candidate?.stamp == nil ? nil : candidate,
            exactRevision: duplicateChoices.resultRevision, replacesResult: displayedDuplicates?.result != nil)
    }

    func startVisualExactSearch(_ selection: VisualExactSearch, source: DuplicatePreviewRequest) async throws {
        guard let client, let stamp = source.stamp, visualExactSearchStillApplies(selection, source: source) else {
            throw DuplicatePreviewError.unverified
        }
        let owner = selection.mode == .pdfs ? pdfSearch : imageSearch
        try await owner.verifyForExactSearch(source, resultID: selection.resultID, client: client)
        try Task.checkCancellation()
        guard self.client === client, visualExactSearchStillApplies(selection, source: source) else {
            throw DuplicatePreviewError.unverified
        }
        duplicateChoices.chooseIndependentFolder(selection.folder)
        duplicateChoices.referenceRoot = selection.folder
        duplicateChoices.referencePath = source.path
        folderDuplicateSearch.search(.init(path: selection.folder, referencePath: source.path, referenceStamp: stamp), client: client)
        duplicateMode = .exact
    }

    private func visualExactSearchStillApplies(_ selection: VisualExactSearch, source: DuplicatePreviewRequest) -> Bool {
        guard let current = visualExactSearch(), current.resultID == selection.resultID, current.mode == selection.mode,
              current.folder == selection.folder, current.exactRevision == selection.exactRevision else { return false }
        return source == current.reference || (source == selection.candidate && source == current.candidate)
    }
}
