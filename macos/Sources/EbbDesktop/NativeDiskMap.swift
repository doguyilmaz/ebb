import SwiftUI

struct NativeDiskMap: NSViewRepresentable {
    let configuration: DiskMapConfiguration
    let open: (String) -> Void
    let select: (String) -> Void
    let inspect: (String) -> Void
    var hover: (DiskChartPart?) -> Void = { _ in }

    var escape: (() -> Void)? = nil

    func makeNSView(context: Context) -> DiskMapNSView { DiskMapNSView() }
    func updateNSView(_ view: DiskMapNSView, context: Context) {
        view.open = open
        view.select = select
        view.inspect = inspect
        view.hover = hover
        view.escape = escape
        view.configure(configuration)
    }
}
