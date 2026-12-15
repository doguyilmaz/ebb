import EbbCore

extension EbbStore {
    func reconcile(_ current: Status, reportRepeatedScanFailure: Bool = false) async {
        let changed = status?.last != current.last
        accept(current, reportRepeatedScanFailure: reportRepeatedScanFailure)
        if changed { await load(force: true) }
    }

    func receive(_ event: EbbEvent, from source: EbbClient? = nil) async throws {
        guard !Task.isCancelled, source == nil || client === source else { return }
        switch event.name {
        case "sync.required":
            progress = nil
            liveOperations.duplicates = nil
            invalidateResults()
            await refresh(includeDuplicates: true)
        case "scan.progress":
            let sample = try event.decode(EbbCore.Progress.self)
            markStatusAvailable()
            progress = sample
        case "duplicates.progress":
            liveOperations.duplicates = try event.decode(DuplicateProgress.self)
            if duplicates?.running != true { duplicates = DuplicatesState(running: true, result: duplicates?.result) }
        case "plan.progress":
            if cleaning { liveOperations.cleanup = try event.decode(PlanEvent.self) }
        case "duplicates.done":
            guard let client else { return }
            let state: DuplicatesState = try await client.get("/duplicates")
            guard self.client === client, !Task.isCancelled else { return }
            duplicates = state
            liveOperations.duplicates = nil
            pages.loadedSections.remove(.duplicates)
        case "scan.done", "findings.changed", "plan.done", "history.changed":
            let completed = event.name == "scan.done"
            if completed, (try? event.decode(FailedScanEvent.self)) != nil, let client {
                progress = nil
                let current: Status = try await client.get("/status")
                guard self.client === client, !Task.isCancelled else { return }
                await reconcile(current)
                return
            }
            // Keep the final sample until status replaces it. Clearing it here
            // would restart the indeterminate meter while the scan still reads as running.
            if completed { statusRevision &+= 1 }
            invalidateResults()
            await refresh(completingScan: completed)
        case "plans.changed": await refreshReviews()
        case "protection.changed":
            invalidateResults()
            await load(force: true)
        default: break
        }
    }
}

private struct FailedScanEvent: Decodable, Sendable {
    let error: String
}
