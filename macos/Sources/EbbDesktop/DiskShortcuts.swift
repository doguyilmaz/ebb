import EbbCore

struct DiskShortcuts {
    let owner: EbbClient
    let rows: [MountedDisk]

    static func load(from client: EbbClient) async throws -> Self {
        let disks: [MountedDisk]
        do {
            disks = try await client.get("/storage/disks")
        } catch EbbClientError.http(let status, _, _) where status == 404 || status == 405 {
            // Older services still provide disk names and paths for discovery.
            // Never authorize a direct scan using that display-only response.
            let legacy: [MountedDisk] = try await client.get("/volumes")
            return Self(owner: client, rows: legacy, allowsDirectScan: false)
        }
        return Self(owner: client, rows: disks, allowsDirectScan: true)
    }

    private let allowsDirectScan: Bool

    func identity(for disk: MountedDisk) -> String? {
        guard allowsDirectScan, !disk.network else { return nil }
        return StoragePickerSource.disk(disk).rootIdentity
    }

    @MainActor func activate(_ disk: MountedDisk, in store: EbbStore) async {
        guard !Task.isCancelled, !store.working, let client = store.client else { return }
        guard client === owner else {
            store.liveScan.notice = .locationUnavailable(disk.path)
            store.showStoragePicker = true
            return
        }
        guard let identity = identity(for: disk) else {
            store.showStoragePicker = true
            return
        }
        await store.scan(root: disk.path, expectedRootIdentity: identity)
    }
}
