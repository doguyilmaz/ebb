import AppKit

final class NativeFileHeaderView: NSView {
    weak var table: NSTableView?
    var onSort: (NSTableColumn) -> Void = { _ in }
    var sortColumn = "size"
    var ascending = false
    override var isFlipped: Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        guard let table else { return }
        for (index, column) in table.tableColumns.enumerated() where !column.title.isEmpty && !column.isHidden {
            let rect = convert(table.rect(ofColumn: index), from: table)
            let attributes: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: NSColor.secondaryLabelColor]
            let title = NSAttributedString(string: column.title, attributes: attributes)
            let trailing = ["size", "files"].contains(column.identifier.rawValue)
            let x = index == 0 ? rect.minX + 72 : trailing ? rect.maxX - title.size().width - 20 : rect.minX + 14
            title.draw(at: CGPoint(x: x, y: 10))
            if column.identifier.rawValue == sortColumn {
                NSImage(systemSymbolName: ascending ? "chevron.up" : "chevron.down", accessibilityDescription: nil)?
                    .draw(in: CGRect(x: x + title.size().width + 6, y: 13, width: 8, height: 8))
            }
        }
        let pixel = 1 / (window?.backingScaleFactor ?? 1)
        let rule = CGRect(x: 20, y: bounds.maxY - pixel, width: max(0, bounds.width - 40), height: pixel)
        EbbTheme.nativeLine.setFill()
        backingAlignedRect(rule, options: .alignAllEdgesNearest).fill()
    }

    override func mouseDown(with event: NSEvent) {
        guard let table, table.isEnabled else { return }
        let x = table.convert(event.locationInWindow, from: nil).x
        let index = table.column(at: NSPoint(x: x, y: 0))
        guard table.tableColumns.indices.contains(index), table.tableColumns[index].identifier.rawValue != "finder" else { return }
        onSort(table.tableColumns[index])
    }

    override func layout() {
        super.layout()
        guard let table else { return }
        let elements: [DiskMapAccessibilityElement] = table.tableColumns.enumerated().compactMap { index, column in
            guard !column.title.isEmpty && !column.isHidden else { return nil }
            let element = DiskMapAccessibilityElement { [weak self, id = column.identifier] in
                guard let self, let column = self.table?.tableColumns.first(where: { $0.identifier == id }) else { return }
                self.onSort(column)
            }
            element.setAccessibilityRole(.button)
            element.setAccessibilityLabel("Sort by " + column.title)
            element.setAccessibilityValue(column.identifier.rawValue == sortColumn ? (ascending ? "Ascending" : "Descending") : "Not sorted")
            element.setAccessibilityEnabled(table.isEnabled)
            element.setAccessibilityParent(self)
            let rect = convert(table.rect(ofColumn: index), from: table)
            element.setAccessibilityFrameInParentSpace(CGRect(x: rect.minX, y: 0, width: rect.width, height: 38))
            return element
        }
        setAccessibilityChildren(elements)
    }
}
