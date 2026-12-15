import EbbCore

extension EbbStore {
    func refresh(includeDuplicates: Bool = false, completingScan: Bool = false) async {
        guard !Task.isCancelled, let client else { return }
        if let request = workspaceRefresh, request.client === client, let task = request.task {
            if completingScan { request.completionRevision = statusRevision }
            request.repeatRequested = true
            request.includeDuplicates = request.includeDuplicates || includeDuplicates
            await task.value
            return
        }
        cancelRefresh()
        let request = WorkspaceRefreshRequest(client: client)
        request.includeDuplicates = includeDuplicates
        if completingScan { request.completionRevision = statusRevision }
        workspaceRefresh = request
        let task = Task { [weak self] in
            defer { request.task = nil }
            guard let self else { return }
            defer { if workspaceRefresh === request { workspaceRefresh = nil } }
            await performRefresh(client, request: request)
        }
        request.task = task
        await task.value
    }

    func cancelRefresh() {
        workspaceRefresh?.task?.cancel()
        workspaceRefresh = nil
    }

    private func performRefresh(_ client: EbbClient, request: WorkspaceRefreshRequest) async {
        repeat {
            guard ownsRefresh(client, request: request) else { return }
            request.repeatRequested = false
            startReviewRefresh()
            do {
                let current: Status = try await client.get("/status")
                guard ownsRefresh(client, request: request) else { return }
                if request.repeatRequested, request.completionRevision != nil { continue }
                accept(current, afterCompletion: request.completionRevision == statusRevision)
                request.completionRevision = nil
                if duplicates?.running == true || request.includeDuplicates {
                    request.includeDuplicates = false
                    let state: DuplicatesState = try await client.get("/duplicates")
                    guard ownsRefresh(client, request: request) else { return }
                    duplicates = state
                }
                async let pageLoad: Void = load(force: true)
                async let capacityLoad: Void = refreshCapacity()
                _ = await (pageLoad, capacityLoad)
            } catch {
                if ownsRefresh(client, request: request) {
                    if request.repeatRequested, request.completionRevision != nil { continue }
                    if request.completionRevision == statusRevision, scanRunning {
                        statusUnavailable = true
                        progress = nil
                    }
                    capacityState.invalidate()
                    self.error = error.localizedDescription
                }
            }
        } while ownsRefresh(client, request: request) && request.repeatRequested
    }

    private func ownsRefresh(_ client: EbbClient, request: WorkspaceRefreshRequest) -> Bool {
        !Task.isCancelled && self.client === client && workspaceRefresh === request
    }
}
