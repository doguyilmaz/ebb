import EbbCore
import Foundation

struct AppInspectionReady {
    let id: String
    let report: ApplicationInspectionReport
    let inventory: AppFileInventory
    private let locationOffsets: [String: Int]
    let expires: Date
    let observation: ApplicationInspection
    let checkTime: Date
    private let hasCompletionTime: Bool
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

    func location(at path: String) -> ApplicationInspectionLocation? {
        guard let index = locationOffsets[path] else { return nil }
        if index >= 0 {
            let location = report.locations[index]
            return location.path.utf8.elementsEqual(path.utf8) ? location : nil
        }
        // Distinct filesystem spellings can share a Swift dictionary key.
        return report.locations.first { $0.path.utf8.elementsEqual(path.utf8) }
    }

    private static func parseTime(_ value: String) -> Date? {
        (try? Date.ISO8601FormatStyle(includingFractionalSeconds: true).parse(value)) ??
            (try? Date.ISO8601FormatStyle().parse(value))
    }

    func timeLabel(current: Bool, compact: Bool = false) -> String {
        let title = hasCompletionTime ? (current ? "Last check" : "Earlier check") :
            (current ? "Result received" : "Earlier result received")
        if compact {
            let today = Calendar.current.isDateInToday(checkTime)
            return title + " · " + checkTime.formatted(date: today ? .omitted : .numeric, time: today ? .shortened : .omitted)
        }
        return title + " · " + checkTime.formatted(date: .abbreviated, time: .shortened)
    }

    // Build and sort the outline away from the main actor. Its UI owner receives
    // the finished inventory and is the only actor that mutates its filter cache.
    static func prepare(_ inspection: ApplicationInspection) async -> sending AppInspectionReady? {
        guard !Task.isCancelled else { return nil }
        return AppInspectionReady(inspection)
    }

    init?(_ inspection: ApplicationInspection, receivedAt: Date = Date()) {
        guard inspection.state == "ready", let report = inspection.report,
              report.application.path.utf8.elementsEqual(inspection.path.utf8),
              let expires = Self.parseTime(inspection.expires) else { return nil }
        id = inspection.id; self.report = report; inventory = AppFileInventory(report: report); self.expires = expires; observation = inspection
        let completed = inspection.checkedAt.flatMap(Self.parseTime)
        checkTime = completed ?? receivedAt
        hasCompletionTime = completed != nil
        reviewableBytes = inventory.measuredBytes(in: inventory.removablePaths)
        storage = AppInspectionStorageSummary(report: report)
        var offsets: [String: Int] = [:]
        offsets.reserveCapacity(report.locations.count)
        var kept = 0
        for (index, location) in report.locations.enumerated() {
            if offsets.updateValue(index, forKey: location.path) != nil { offsets[location.path] = -1 }
            if !location.canSelectForRemoval { kept += 1 }
        }
        locationOffsets = offsets
        keptCount = kept
    }
}
