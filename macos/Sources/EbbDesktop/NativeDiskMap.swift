import SwiftUI

struct NativeDiskMap: NSViewRepresentable {
    let configuration: DiskMapConfiguration
    let open: (String) -> Void
    @Binding var cleanupSelection: Set<String>
    let inspect: (String) -> Void
    var hover: (DiskChartPart?) -> Void = { _ in }

    var escape: (() -> Void)? = nil
    var showContents: ((String) -> Void)? = nil
    var hoverLink: DiskMapHoverState? = nil
    var allowsLiveFileActions: () -> Bool = { true }
    var keyboardFocus: ((DiskMapNSView) -> Void)? = nil

    func makeNSView(context: Context) -> DiskMapNSView { DiskMapNSView() }
    func updateNSView(_ view: DiskMapNSView, context: Context) {
        guard !view.isDetached else { return }
        view.open = open
        view.cleanupSelection = $cleanupSelection
        view.inspect = inspect
        view.hover = hover
        view.escape = escape
        view.showContents = showContents
        view.allowsLiveFileActions = allowsLiveFileActions
        view.setInteractive(context.environment.isEnabled)
        view.configure(configuration)
        view.connectHover(hoverLink)
        view.keyboardFocusOnLayout = context.environment.isEnabled ? keyboardFocus : nil
    }
    static func dismantleNSView(_ view: DiskMapNSView, coordinator: ()) { view.detach() }
}
