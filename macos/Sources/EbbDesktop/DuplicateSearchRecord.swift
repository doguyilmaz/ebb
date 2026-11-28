import EbbCore

@MainActor
struct DuplicateSearchRecord {
    let headline: String
    let location: String
    let minimum: String?
    let completed: String
    let detail: String

    var title: String { [headline, location, minimum, completed].compactMap { $0 }.joined(separator: " · ") }

    init(_ result: DuplicateResult, headline: String) {
        self.headline = headline
        let folder = DiskFormat.locationName(result.root)
        let target: String
        if let reference = result.referencePath {
            location = DiskFormat.locationName(reference) + " in " + folder
            minimum = nil
            target = DuplicateSearchSelection.Target.file(reference).detail
        } else {
            location = folder
            minimum = result.minSize.map { ($0 == 1 << 20 ? "1 MiB" : DiskFormat.bytes($0)) + " minimum" }
            target = result.minSize.map { DuplicateSearchSelection.Target.all(minimumBytes: $0).detail } ?? "Minimum size not recorded"
        }
        completed = DiskFormat.date(result.time)
        detail = result.root + " · " + target
    }
}
