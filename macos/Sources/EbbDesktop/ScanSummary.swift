import EbbCore

@MainActor
struct ScanSummary {
    let title: String
    let explanation: String
    let detail: String
    let onlineOnly: (counts: String, explanation: String)?
    let readIssues: (count: String?, explanation: String)?

    init(_ meta: Meta) {
        if meta.incremental == true {
            let changed = meta.changed ?? 0 // The service omits a zero count in JSON.
            title = changed == 0 ? "No changes reported" : "Change check complete"
            explanation = changed == 0
                ? "macOS reported no changed folders. Use Scan to read every accessible folder again."
                : "Folders reported as changed were read again. Use Scan for a complete read of this location."
            detail = "\((meta.changed ?? 0).formatted()) folders rechecked · " + DiskFormat.date(meta.time)
        } else {
            title = meta.hasLimitedCoverage ? "Scan finished" : "Full scan complete"
            explanation = meta.hasLimitedCoverage
                ? "Totals reflect the items this scan could read."
                : "Every accessible folder in this location was read from the file system."
            detail = "\(meta.files.formatted()) files · " + DiskFormat.date(meta.time)
        }
        if let observed = meta.onlineOnly, observed.files > 0 || observed.folders > 0 {
            var counts: [String] = []
            if observed.files > 0 {
                counts.append("\(observed.files.formatted()) \(observed.files == 1 ? "file" : "files")")
            }
            if observed.folders > 0 {
                counts.append("\(observed.folders.formatted()) \(observed.folders == 1 ? "folder" : "folders")")
            }
            let explanation = observed.folders > 0
                ? "Folders skipped without downloading.\nCleanup keeps these items in place."
                : "Files count as 0 B and are not downloaded.\nCleanup keeps these items in place."
            onlineOnly = (counts.joined(separator: " · "), explanation)
        } else {
            onlineOnly = nil
        }
        if let coverage = meta.readCoverage, coverage.isLimited {
            let count: String? = coverage.skipped > 0
                ? "\(coverage.skipped.formatted()) \(coverage.skipped == 1 ? "read issue" : "read issues")" : nil
            let explanation = coverage.earlier
                ? "Earlier reads also had gaps. Check access or the connection, then run a full scan."
                : "Some files or folders are missing from these totals. Check access or the connection, then run a full scan."
            readIssues = (count, explanation)
        } else {
            readIssues = nil
        }
    }
}
