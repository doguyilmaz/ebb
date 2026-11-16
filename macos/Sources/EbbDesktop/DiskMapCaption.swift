import SwiftUI

struct DiskMapCaption: NSViewRepresentable {
    let configuration: DiskMapConfiguration
    let state: DiskMapHoverState

    func makeNSView(context: Context) -> DiskMapCaptionView { DiskMapCaptionView() }
    func updateNSView(_ view: DiskMapCaptionView, context: Context) {
        view.configure(configuration, state: state, enabled: context.environment.isEnabled)
    }
    static func dismantleNSView(_ view: DiskMapCaptionView, coordinator: ()) { view.detach() }
}
