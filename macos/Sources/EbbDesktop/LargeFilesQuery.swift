struct LargeFilesQuery: Equatable {
    let path: String
    let scanID: String
    let revision: Int
    let client: ObjectIdentifier
    let minimumBytes: Int
    let olderThanDays: Int

    @MainActor var endpoint: String {
        DiskFormat.query("/files", ["path": path, "minSize": String(minimumBytes),
                                    "olderThanDays": String(olderThanDays), "limit": "2000"])
    }
}
