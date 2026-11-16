import AppKit

final class DuplicateMatchScrollView: NSScrollView {
    override func tile() {
        super.tile()
        guard let table = documentView as? NSTableView,
              let column = table.tableColumns.first, contentSize.width > 0 else { return }
        // SwiftUI can install the document before the scroll view receives its
        // final frame. Fit to the viewport on every native resize, not the
        // provisional column width used during creation.
        let width = contentSize.width
        if abs(column.width - width) > 0.5 { column.width = width }
        if abs(table.frame.width - width) > 0.5 {
            table.setFrameSize(NSSize(width: width, height: table.frame.height))
        }
    }
}
