import EbbCore

extension EbbStore {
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
        let previous = appsState.entry(at: appsState.selectedPath)
        appsState.replaceCatalogue(catalogue)
        let metadata: ApplicationMetadata? = if case .live(let app)? = previous { app } else { nil }
        appInspection.reconcileCatalogue(catalogue, previous: metadata)
        return .updated
    }
}
