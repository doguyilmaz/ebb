import EbbCore

struct AppInspectionStorageSummary {
    private let applicationBytes: UInt64?
    private let relatedBytes: UInt64?
    private let partial: Bool

    @MainActor var app: String { applicationBytes.map(DiskFormat.bytes) ?? "—" }
    @MainActor var data: String {
        guard let relatedBytes else { return "—" }
        return (partial ? "≥ " : "") + DiskFormat.bytes(relatedBytes)
    }

    init(report: ApplicationInspectionReport) {
        applicationBytes = report.locations.first { $0.role == "application" && FilePathKey.matches($0.path, report.application.path) }?.bytes
        var total: UInt64 = 0
        var missingSize = false
        var overflow = false
        for location in report.locations where location.role != "application" {
            guard let bytes = location.bytes else { missingSize = true; continue }
            let sum = total.addingReportingOverflow(bytes)
            if sum.overflow { overflow = true; break }
            total = sum.partialValue
        }
        partial = missingSize || !report.complete
        relatedBytes = overflow || (partial && total == 0) ? nil : total
    }
}
