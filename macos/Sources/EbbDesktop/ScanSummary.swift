import EbbCore

@MainActor
struct ScanSummary {
    let title: String
    let explanation: String
    let detail: String

    init(_ meta: Meta) {
        if meta.incremental == true {
            let changed = meta.changed ?? 0 // The service omits a zero count in JSON.
            title = changed == 0 ? "No changes reported" : "Change check complete"
            explanation = changed == 0
                ? "macOS reported no changed folders. Use Scan to read every accessible folder again."
                : "Folders reported as changed were read again. Use Scan for a complete read of this location."
            detail = "\((meta.changed ?? 0).formatted()) folders rechecked · " + DiskFormat.date(meta.time)
        } else {
            title = "Full scan complete"
            explanation = "Every accessible folder in this location was read from the file system."
            detail = "\(meta.files.formatted()) files · " + DiskFormat.date(meta.time)
        }
    }
}
