import EbbCore
import Foundation

extension EbbStore {
    var supportsFolderDuplicates: Bool { engineCapabilities.contains("independent-folder-duplicates-v1") }
    var supportsFolderDuplicateRemoval: Bool { engineCapabilities.contains("independent-folder-duplicate-removal-v1") }
    var duplicateContextRoot: String? { duplicateChoices.independentFolder ?? status?.last?.root }
    var duplicateSearchPath: String? { duplicateChoices.independentFolder ?? duplicateChoices.scope(for: status?.last?.root) ?? status?.last?.root }
    var displayedDuplicates: DuplicatesState? {
        duplicateChoices.independentFolder == nil ? duplicates : folderDuplicateSearch.phase.displayState
    }
    var duplicateReferenceSupported: Bool {
        duplicateChoices.independentFolder == nil ? supportsReferenceDuplicates : supportsFolderDuplicates
    }

    func useDiskScanForDuplicates() async {
        guard !working, let client, status?.last != nil else { return }
        await folderDuplicateSearch.stop()
        guard self.client === client, !Task.isCancelled else { return }
        duplicateChoices.independentFolder = nil
        duplicateChoices.scopePath = nil; duplicateChoices.scopeRoot = nil
        duplicateChoices.clearReference()
    }

    func reviewDuplicateMatches(_ result: DuplicateResult, groups: Set<String>, keeping keepers: [String: String]) async {
        guard !Task.isCancelled, !working, displayedDuplicates?.result == result,
              staleDuplicateResultTime != result.time else { return }
        let selection = result.removalSelection(keeping: keepers, including: groups)
        guard !selection.keepPaths.isEmpty else { return }
        if duplicateChoices.independentFolder != nil {
            guard let ready = folderDuplicateSearch.phase.ready, ready.result == result else { return }
            await plan(.init(folderSearch: ready.id, source: "ui", duplicates: selection))
        } else {
            await plan(.init(source: "ui", duplicates: selection))
        }
    }
}
