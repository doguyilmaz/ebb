import Combine
import EbbCore

@MainActor
final class LiveScanState: ObservableObject {
    @Published var progress: EbbCore.Progress?
    @Published var command: ScanCommand = .idle
    @Published var notice: ScanNotice?
    @Published var savedLocationIssue: SavedLocationIssue?
    @Published var checkingSavedLocation = false
    @Published var stopped = false
    @Published var firstScanLocation: FirstScanLocation?
    var stopRequested = false

    var displayedNotice: ScanNotice? {
        notice ?? savedLocationIssue.map { .locationUnavailable($0.root, failure: $0.failure) }
    }

    func activityTitle(isRunning: Bool) -> String? {
        if command == .stopping { return "Stopping scan…" }
        switch progress?.phase {
        case "checking-changes": return "Checking for changes…"
        case "analyzing": return "Preparing your results…"
        default:
            if let progress {
                let unit = progress.files == 1 ? "file" : "files"
                return "Scanning · \(progress.files.formatted()) \(unit)"
            }
        }
        if isRunning { return "Scanning…" }
        if case .starting(let mode, _) = command {
            return mode == .changes ? "Checking for changes…" : "Starting full scan…"
        }
        return nil
    }
}
