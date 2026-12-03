import EbbCore
import Foundation

struct AppInspectionReady {
    let id: String
    let report: ApplicationInspectionReport
    let inventory: AppFileInventory
    let expires: Date
    let observation: ApplicationInspection
    let receivedAt: Date
    let storage: AppInspectionStorageSummary
    let reviewableBytes: UInt64?
    let keptCount: Int
    var clearedSelections: [AppReviewLocation] = []

    var libraryStatus: String {
        guard report.complete else { return "Partial result" }
        return inventory.removablePaths.isEmpty ? "Files checked" : "Ready to review"
    }

    var emptyReviewMessage: String? {
        guard inventory.removablePaths.isEmpty else { return nil }
        if !report.complete { return "No files available for removal in this partial check" }
        if report.locations.isEmpty { return "No files found in this check" }
        return "All checked files stay on your Mac"
    }

    var selectionChangeNotice: String? {
        guard !clearedSelections.isEmpty else { return nil }
        let count = clearedSelections.count
        return "\(count.formatted()) earlier \(count == 1 ? "selection" : "selections") cleared"
    }

    // Build and sort the outline away from the main actor. Its UI owner receives
    // the finished inventory and is the only actor that mutates its filter cache.
    static func prepare(_ inspection: ApplicationInspection) async -> sending AppInspectionReady? {
        guard !Task.isCancelled else { return nil }
        return AppInspectionReady(inspection)
    }

    init?(_ inspection: ApplicationInspection, receivedAt: Date = Date()) {
        guard inspection.state == "ready", let report = inspection.report,
              report.application.path == inspection.path,
              let expires = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(inspection.expires)) ?? (try? Date.ISO8601FormatStyle().parse(inspection.expires)) else { return nil }
        id = inspection.id; self.report = report; inventory = AppFileInventory(report: report); self.expires = expires; observation = inspection
        self.receivedAt = receivedAt
        reviewableBytes = inventory.measuredBytes(in: inventory.removablePaths)
        storage = AppInspectionStorageSummary(report: report)
        keptCount = report.locations.reduce(0) { count, location in count + (location.canSelectForRemoval ? 0 : 1) }
    }
}
