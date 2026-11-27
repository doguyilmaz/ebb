import SwiftUI

/// The landing map and its short legend share one native hover lifetime.
struct OverviewMapSurface: NSViewRepresentable {
    let configuration: DiskMapConfiguration
    let open: (String) -> Void
    @Binding var cleanupSelection: Set<String>
    let inspect: (String) -> Void
    let showContents: (String) -> Void
    var allowsLiveFileActions: () -> Bool = { true }
    @Environment(\.browseDetailDismiss) private var dismissCoveredDetails

    func makeNSView(context: Context) -> OverviewMapNSView { OverviewMapNSView() }
    func updateNSView(_ view: OverviewMapNSView, context: Context) {
        guard !view.isDetached else { return }
        view.map.open = open
        view.map.cleanupSelection = $cleanupSelection
        view.map.inspect = inspect
        view.map.dismissCoveredDetails = dismissCoveredDetails
        view.map.showContents = showContents
        view.map.allowsLiveFileActions = allowsLiveFileActions
        view.configure(configuration, enabled: context.environment.isEnabled)
    }
    static func dismantleNSView(_ view: OverviewMapNSView, coordinator: ()) { view.detach() }
}
