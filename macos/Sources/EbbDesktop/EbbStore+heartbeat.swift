import EbbCore

extension EbbStore {
    /// One tick of the existing connection timer. Retired connections cannot
    /// publish status or invalidate a replacement connection's capacity.
    func pollConnection(_ client: EbbClient) async {
        guard self.client === client, !Task.isCancelled else { return }
        do {
            let current: Status = try await client.get("/status")
            guard self.client === client, !Task.isCancelled else { return }
            await reconcile(current)
            guard self.client === client, !Task.isCancelled else { return }
            await refreshCapacity()
            guard self.client === client, !Task.isCancelled else { return }
            if duplicates?.running == true {
                let state: DuplicatesState = try await client.get("/duplicates")
                guard self.client === client, !Task.isCancelled else { return }
                duplicates = state
            }
        } catch {
            guard self.client === client, !Task.isCancelled else { return }
            capacityState.invalidate()
            eventWarning = "ebb is not answering. Reconnect to try again."
        }
    }
}
