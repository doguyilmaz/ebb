import EbbCore
import Foundation

@MainActor
struct AppInspectionStorageSummary {
    let app: String
    let data: String

    init(report: ApplicationInspectionReport?) {
        guard let report else { app = "—"; data = "—"; return }
        app = report.locations.first { $0.role == "application" && $0.path == report.application.path }?.bytes.map(DiskFormat.bytes) ?? "—"
        let locations = report.locations.filter { $0.role != "application" }
        let known = locations.compactMap(\.bytes)
        guard report.complete || !known.isEmpty else { data = "—"; return }
        guard !known.isEmpty || locations.isEmpty else { data = "—"; return }
        var total: UInt64 = 0
        for bytes in known {
            let sum = total.addingReportingOverflow(bytes)
            guard !sum.overflow else { data = "—"; return }
            total = sum.partialValue
        }
        let partial = known.count != locations.count || !report.complete
        guard !partial || total > 0 else { data = "—"; return }
        data = (partial ? "≥ " : "") + DiskFormat.bytes(total)
    }
}
