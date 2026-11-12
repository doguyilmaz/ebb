import Combine
import EbbCore

@MainActor
final class LiveScanState: ObservableObject {
    @Published var progress: EbbCore.Progress?
}
