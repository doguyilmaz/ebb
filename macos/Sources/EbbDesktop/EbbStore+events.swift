import EbbCore

extension EbbStore {
    func reconcile(_ current: Status) async {
        let changed = status?.last != current.last
        accept(current)
        if changed { await load(force: true) }
    }

    func receive(_ event: EbbEvent) async throws {
        switch event.name {
        case "scan.progress": progress = try event.decode(EbbCore.Progress.self)
        case "duplicates.progress":
            liveOperations.duplicates = try event.decode(DuplicateProgress.self)
            if !duplicateRunning { duplicates = DuplicatesState(running: true, result: duplicates?.result) }
        case "plan.progress":
            if cleaning { liveOperations.cleanup = try event.decode(PlanEvent.self) }
        case "duplicates.done":
            if let client { duplicates = try await client.get("/duplicates") }
            liveOperations.duplicates = nil
            pages.loadedSections.remove(.duplicates)
        case "scan.done", "findings.changed", "plan.done", "history.changed":
            if event.name == "scan.done" { progress = nil }
            invalidateResults()
            await refresh()
        case "plans.changed": await refreshReviews()
        default: break
        }
    }
}
