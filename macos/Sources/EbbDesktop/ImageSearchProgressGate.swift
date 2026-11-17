import EbbRuntime
import Dispatch

/// Bound presentation updates without delaying phase changes or final progress.
/// No timer or queued update can outlive a source change/cancellation.
struct ImageSearchProgressGate {
    private var emitted: ImageCatalogComparisonProgress?
    private var time: UInt64?

    mutating func accepts(_ value: ImageCatalogComparisonProgress, now: UInt64 = DispatchTime.now().uptimeNanoseconds) -> Bool {
        guard emitted != value else { return false }
        let changedPhase: Bool
        switch (emitted, value) {
        case (.loading?, .loading), (.comparing?, .comparing), (.validating?, .validating): changedPhase = false
        default: changedPhase = true
        }
        let complete: Bool
        switch value {
        case .loading(let done, let total), .comparing(let done, let total), .validating(let done, let total): complete = done >= total
        }
        guard changedPhase || complete || time.map({ now >= $0 && now - $0 >= 100_000_000 }) != false else { return false }
        emitted = value; time = now
        return true
    }
}
