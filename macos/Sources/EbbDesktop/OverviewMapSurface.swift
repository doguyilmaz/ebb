import SwiftUI

/// The landing map and its short legend share one native hover lifetime.
struct OverviewMapSurface: NSViewRepresentable {
    let configuration: DiskMapConfiguration
    let open: (String) -> Void
    let select: (String) -> Void
    let inspect: (String) -> Void
    let showContents: (String) -> Void

    func makeNSView(context: Context) -> OverviewMapNSView { OverviewMapNSView() }
    func updateNSView(_ view: OverviewMapNSView, context: Context) {
        guard !view.isDetached else { return }
        view.map.open = open; view.map.select = select; view.map.inspect = inspect
        view.map.showContents = showContents
        view.configure(configuration, enabled: context.environment.isEnabled)
    }
    static func dismantleNSView(_ view: OverviewMapNSView, coordinator: ()) { view.detach() }
}
