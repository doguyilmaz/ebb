import EbbCore

enum AppLibraryRefreshOutcome {
    case updated, retired, deferred, incomplete([ApplicationCatalogueIssue])
}
