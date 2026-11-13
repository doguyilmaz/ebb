import EbbCore

@MainActor
struct ScanSummary {
    let title: String
    let explanation: String
    let detail: String

    init(_ meta: Meta) {
        if meta.incremental == true {
            let changed = meta.changed ?? 0 // The service omits a zero count in JSON.
            title = changed == 0 ? "No changes found" : "Change check complete"
            explanation = changed == 0
                ? "The macOS change history found no folders to recheck. Your previous scan is still current."
                : "Changed folders were read again. Folders that have not changed keep their previous results."
            detail = "\((meta.changed ?? 0).formatted()) folders rechecked · " + DiskFormat.date(meta.time)
        } else {
            title = "Full scan complete"
            explanation = "Every accessible folder in this location was read from the file system. Previous folder results were not reused."
            detail = "\(meta.files.formatted()) files · " + DiskFormat.date(meta.time)
        }
    }
}
