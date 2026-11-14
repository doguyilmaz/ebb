import Combine
import EbbCore

@MainActor
final class LiveScanState: ObservableObject {
    @Published var progress: EbbCore.Progress?
    @Published var command: ScanCommand = .idle
    @Published var notice: ScanNotice?
    @Published var stopped = false
    var stopRequested = false
}
