import EbbCore

extension EbbStore {
    func refreshCapacity() async {
        guard !Task.isCancelled, let client, let snapshot = status?.last,
              engineCapabilities.contains("current-volume-capacity-v1") else {
            if !Task.isCancelled { capacityState.invalidate() }
            return
        }
        await capacityState.refresh(snapshot: snapshot) {
            try await client.get(DiskFormat.query("/volume/current", ["scan": snapshot.id]))
        }
    }
}
