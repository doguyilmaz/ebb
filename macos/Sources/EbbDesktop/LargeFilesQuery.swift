enum LargeFileKind: String, CaseIterable {
    case all, archives, installers, photos, videos, pdf
    var title: String {
        switch self {
        case .all: "All types"
        case .archives: "Archives"
        case .installers: "Disk images & installers"
        case .photos: "Photos & images"
        case .videos: "Videos"
        case .pdf: "PDFs"
        }
    }
}

struct LargeFilesQuery: Hashable {
    let path: String
    let scanID: String
    let revision: Int
    let client: ObjectIdentifier
    let minimumBytes: Int
    let olderThanDays: Int
    var kind: LargeFileKind = .all

    func hash(into hasher: inout Hasher) {
        hasher.combine(FilePathKey(path: path))
        hasher.combine(scanID)
        hasher.combine(client)
        hasher.combine(revision)
        hasher.combine(minimumBytes)
        hasher.combine(olderThanDays)
        hasher.combine(kind)
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        FilePathKey.matches(lhs.path, rhs.path) && lhs.client == rhs.client && lhs.scanID == rhs.scanID &&
            lhs.revision == rhs.revision && lhs.minimumBytes == rhs.minimumBytes && lhs.olderThanDays == rhs.olderThanDays && lhs.kind == rhs.kind
    }

    @MainActor var endpoint: String {
        var query = ["path": path, "minSize": String(minimumBytes), "olderThanDays": String(olderThanDays), "limit": "2000"]
        if kind != .all { query["kind"] = kind.rawValue }
        return DiskFormat.query("/files", query)
    }
}
