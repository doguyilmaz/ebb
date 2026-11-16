import EbbCore

@MainActor
struct DuplicateSearchRecord {
    let title: String
    let detail: String

    init(_ result: DuplicateResult) {
        let folder = DiskFormat.locationName(result.root)
        let location: String
        let target: String
        if let reference = result.referencePath {
            location = DiskFormat.locationName(reference) + " in " + folder
            target = "Copies of " + reference
        } else {
            location = folder
            target = result.minSize.map { "Files at least " + DiskFormat.bytes($0) } ?? "Minimum size not recorded"
        }
        title = "Last search · " + location + " · " + DiskFormat.date(result.time)
        detail = result.root + " · " + target
    }
}
