import EbbCore

extension EbbStore {
    func acceptLiveAppCatalogue(_ catalogue: ApplicationCatalogue) {
        let previous: ApplicationMetadata?
        if let path = appInspection.phase.path, case .live(let row) = appsState.entry(at: path) {
            previous = row
        } else {
            previous = nil
        }
        appsState.replaceCatalogue(catalogue)
        if let replacement = appInspection.reconcileCatalogue(catalogue, previous: previous),
           appsState.pendingURL == nil, FilePathKey.matches(appsState.selectedPath, replacement.path) {
            inspectApplication(replacement, force: true)
        }
    }

    func refreshLiveAppLibrary(client: EbbClient, paths: [String]) async throws -> AppLibraryRefreshOutcome {
        guard !Task.isCancelled, self.client === client, section == .apps,
              appsState.usesLiveCatalogue, appsState.chosenPaths.elementsEqual(paths, by: FilePathKey.matches) else { return .retired }
        guard appsState.page == .library, !working, !loading, reviewPlan == nil, !appsState.choosingApplication else { return .deferred }
        let request = pages.request
        let source = appsState.sourceRequest
        let visit = workspaceVisit
        let readID = appsState.catalogueReadID
        let catalogue = try await client.applicationCatalogue(paths: paths)
        try Task.checkCancellation()
        guard self.client === client, workspaceVisit == visit, appsState.sourceRequest == source, section == .apps,
              appsState.usesLiveCatalogue,
              appsState.chosenPaths.elementsEqual(paths, by: FilePathKey.matches) else { return .retired }
        guard appsState.page == .library, !working, !loading, reviewPlan == nil, !appsState.choosingApplication else { return .deferred }
        // A tab change can retire this request without replacing its catalogue.
        // Keep that invalidation pending until Library can read again.
        guard pages.request == request else { return appsState.catalogueReadID == readID ? .deferred : .retired }
        // An omitted bundle in an incomplete read is not evidence of removal.
        guard catalogue.complete else { return .incomplete(catalogue.issues) }
        acceptLiveAppCatalogue(catalogue)
        return .updated
    }
}
