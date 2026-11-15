import EbbCore

extension EbbStore {
    func refreshObservedAppLibrary(client: EbbClient, paths: [String]) async throws -> AppLibraryRefreshOutcome {
        guard self.client === client, section == .apps, appsState.page == .library,
              appsState.usesLiveCatalogue, appsState.chosenPaths == paths else { return .retired }
        guard !working, !loading, reviewPlan == nil else { return .deferred }
        let request = pages.request
        let catalogue = try await client.applicationCatalogue(paths: paths)
        try Task.checkCancellation()
        guard self.client === client, pages.request == request, section == .apps,
              appsState.page == .library, appsState.usesLiveCatalogue,
              appsState.chosenPaths == paths else { return .retired }
        guard !working, !loading, reviewPlan == nil else { return .deferred }
        // An omitted bundle in an incomplete read is not evidence of removal.
        guard catalogue.complete else { return .incomplete(catalogue.issues) }
        let previous = appsState.entry(at: appsState.selectedPath)
        appsState.replaceCatalogue(catalogue)
        let metadata: ApplicationMetadata? = if case .live(let app)? = previous { app } else { nil }
        appInspection.reconcileCatalogue(catalogue, previous: metadata)
        return .updated
    }
}
