import AppKit
import EbbRuntime
import SwiftUI

final class BackgroundItemCell: NSTableCellView {
    private var host: NSHostingView<BackgroundItemRow>?
    func configure(item: BackgroundItem, reveal: @escaping (String) -> Void) {
        let row = BackgroundItemRow(item: item, reveal: reveal)
        if let host { host.rootView = row }
        else {
            let view = NSHostingView(rootView: row)
            addSubview(view)
            host = view
        }
        needsLayout = true
    }
    override func layout() { super.layout(); host?.frame = bounds }
}
