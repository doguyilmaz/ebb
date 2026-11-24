import EbbCore
import Foundation

struct AppInspectionReady {
    let id: String
    let report: ApplicationInspectionReport
    let inventory: AppFileInventory
    let expires: Date
    let observation: ApplicationInspection
    let receivedAt: Date
    let keptCount: Int

    init?(_ inspection: ApplicationInspection, receivedAt: Date = Date()) {
        guard inspection.state == "ready", let report = inspection.report,
              report.application.path == inspection.path,
              let expires = (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(inspection.expires)) ?? (try? Date.ISO8601FormatStyle().parse(inspection.expires)) else { return nil }
        id = inspection.id; self.report = report; inventory = AppFileInventory(report: report); self.expires = expires; observation = inspection
        self.receivedAt = receivedAt
        keptCount = report.locations.reduce(0) { count, location in count + (location.canSelectForRemoval ? 0 : 1) }
    }
}
