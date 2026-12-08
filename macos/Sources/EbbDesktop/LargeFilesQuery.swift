struct LargeFilesQuery: Equatable {
    let path: String
    let scanID: String
    let revision: Int
    let client: ObjectIdentifier
    let minimumBytes: Int
    let olderThanDays: Int

    static func == (lhs: Self, rhs: Self) -> Bool {
        FilePathKey.matches(lhs.path, rhs.path) && lhs.client == rhs.client && lhs.scanID == rhs.scanID &&
            lhs.revision == rhs.revision && lhs.minimumBytes == rhs.minimumBytes && lhs.olderThanDays == rhs.olderThanDays
    }

    @MainActor var endpoint: String {
        DiskFormat.query("/files", ["path": path, "minSize": String(minimumBytes),
                                    "olderThanDays": String(olderThanDays), "limit": "2000"])
    }
}
