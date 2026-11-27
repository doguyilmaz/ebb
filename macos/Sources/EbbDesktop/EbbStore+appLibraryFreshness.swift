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
           appsState.pendingURL == nil, appsState.selectedPath == replacement.path {
            inspectApplication(replacement, force: true)
        }
    }

    func refreshLiveAppLibrary(client: EbbClient, paths: [String]) async throws -> AppLibraryRefreshOutcome {
        guard !Task.isCancelled, self.client === client, section == .apps, appsState.page == .library,
              appsState.usesLiveCatalogue, appsState.chosenPaths == paths else { return .retired }
        guard !working, !loading, reviewPlan == nil, !appsState.choosingApplication else { return .deferred }
        let request = pages.request
        let source = appsState.sourceRequest
        let catalogue = try await client.applicationCatalogue(paths: paths)
        try Task.checkCancellation()
        guard self.client === client, pages.request == request, appsState.sourceRequest == source, section == .apps,
              appsState.page == .library, appsState.usesLiveCatalogue,
              appsState.chosenPaths == paths else { return .retired }
        guard !working, !loading, reviewPlan == nil, !appsState.choosingApplication else { return .deferred }
        // An omitted bundle in an incomplete read is not evidence of removal.
        guard catalogue.complete else { return .incomplete(catalogue.issues) }
        acceptLiveAppCatalogue(catalogue)
        return .updated
    }
}
