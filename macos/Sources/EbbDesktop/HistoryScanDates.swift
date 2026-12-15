import EbbCore
import Foundation

/// Prepare labels once per series, outside the chart marks and menu items.
struct HistoryScanDates {
    struct Entry: Identifiable {
        let snapshot: Meta
        let date: Date?
        let label: String
        var id: String { snapshot.id }
    }

    let entries: [Entry]
    let span: TimeInterval
    let showSeconds: Bool

    @MainActor
    init(_ snapshots: [Meta], chart: Bool = false) {
        let dates = snapshots.map { DiskFormat.parsedDate($0.time) }
        let valid = dates.compactMap { $0 }
        if let first = valid.min(), let last = valid.max() { span = last.timeIntervalSince(first) }
        else { span = 0 }
        let labels = snapshots.indices.map { dates[$0].map(DiskFormat.date) ?? snapshots[$0].time }
        let detailed = (chart && span < 300) || Set(labels).count < labels.count
        showSeconds = detailed
        entries = snapshots.indices.map { index in
            let label = detailed ? dates[index].map(DiskFormat.dateWithSeconds) ?? labels[index] : labels[index]
            return Entry(snapshot: snapshots[index], date: dates[index], label: label)
        }
    }

    func nearest(to date: Date) -> Meta? {
        func distance(_ entry: Entry) -> TimeInterval { abs(entry.date?.timeIntervalSince(date) ?? .infinity) }
        guard let entry = entries.min(by: { distance($0) < distance($1) }), entry.date != nil else { return nil }
        return entry.snapshot
    }
}
