import AppKit
import EbbCore
import SwiftUI

final class InstalledAppListCell: NSTableCellView {
    private var host: NSHostingView<InstalledAppRow>?

    func configure(app: InstalledApp, running: Bool) {
        let row = InstalledAppRow(app: app, running: running)
        if let host { host.rootView = row }
        else {
            let view = NSHostingView(rootView: row)
            addSubview(view)
            host = view
        }
        toolTip = app.name + "\n" + app.path
        needsLayout = true
    }

    override func layout() {
        super.layout()
        host?.frame = bounds.insetBy(dx: 18, dy: 0)
    }
}
