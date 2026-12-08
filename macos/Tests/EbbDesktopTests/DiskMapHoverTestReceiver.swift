@testable import EbbDesktop

@MainActor
final class DiskMapHoverTestReceiver: DiskMapHoverReceiver {
    var last: DiskMapHoverFocus?
    var received = 0
    var onReceive: ((DiskMapHoverFocus?) -> Void)?
    func receiveHover(_ focus: DiskMapHoverFocus?) { last = focus; received += 1; onReceive?(focus) }
}
