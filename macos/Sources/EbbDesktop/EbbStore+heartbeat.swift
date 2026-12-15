import EbbCore

extension EbbStore {
    func markStatusAvailable() {
        statusRevision &+= 1
        if statusUnavailable { statusUnavailable = false }
    }

    /// A late failure cannot invalidate newer evidence from the scan stream.
    func pollConnection(_ client: EbbClient) async {
        guard self.client === client, !Task.isCancelled else { return }
        let revision = statusRevision
        let current: Status
        do {
            current = try await client.get("/status")
        } catch {
            guard self.client === client, !Task.isCancelled, revision == statusRevision else { return }
            capacityState.invalidate()
            if !statusUnavailable { statusUnavailable = true }
            if progress != nil { progress = nil }
            return
        }
        guard self.client === client, !Task.isCancelled, revision == statusRevision else { return }
        await reconcile(current)
        guard self.client === client, !Task.isCancelled else { return }
        await refreshCapacity()
        // A failed duplicate query says nothing about the engine's availability.
        if self.client === client, !Task.isCancelled, duplicates?.running == true,
           let state: DuplicatesState = try? await client.get("/duplicates"),
           self.client === client, !Task.isCancelled, duplicates?.running == true {
            duplicates = state
        }
    }
}
