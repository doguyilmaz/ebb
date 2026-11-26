import AppKit

final class NativeFileHeaderView: NSView {
    weak var table: NSTableView?
    var onSort: (NSTableColumn) -> Void = { _ in }
    private var sortColumn = "size"
    private var ascending = false
    private var sortControls: [NSUserInterfaceItemIdentifier: DiskMapAccessibilityElement] = [:]
    private var exposedColumns: [NSUserInterfaceItemIdentifier] = []
    override var isFlipped: Bool { true }

    func showSort(_ column: String, ascending: Bool) {
        guard sortColumn != column || self.ascending != ascending else { return }
        sortColumn = column
        self.ascending = ascending
        invalidateColumns()
    }

    func invalidateColumns() {
        needsDisplay = true
        needsLayout = true
    }

    func close() {
        for element in sortControls.values {
            element.setAccessibilityEnabled(false)
            element.setAccessibilityParent(nil)
        }
        setAccessibilityChildren(nil)
        sortControls.removeAll()
        exposedColumns.removeAll()
        onSort = { _ in }
        table = nil
    }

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
        var identifiers: [NSUserInterfaceItemIdentifier] = []
        var elements: [DiskMapAccessibilityElement] = []
        for (index, column) in table.tableColumns.enumerated() where !column.title.isEmpty && !column.isHidden {
            let id = column.identifier
            let element = sortControl(for: id)
            element.setAccessibilityLabel("Sort by " + column.title)
            element.setAccessibilityValue(id.rawValue == sortColumn ? (ascending ? "Ascending" : "Descending") : "Not sorted")
            element.setAccessibilityEnabled(table.isEnabled)
            let rect = convert(table.rect(ofColumn: index), from: table)
            element.setAccessibilityFrameInParentSpace(CGRect(x: rect.minX, y: 0, width: rect.width, height: 38))
            identifiers.append(id)
            elements.append(element)
        }
        if exposedColumns != identifiers {
            for hidden in exposedColumns where !identifiers.contains(hidden) {
                sortControls[hidden]?.setAccessibilityEnabled(false)
            }
            exposedColumns = identifiers
            setAccessibilityChildren(elements)
        }
    }

    private func sortControl(for id: NSUserInterfaceItemIdentifier) -> DiskMapAccessibilityElement {
        if let existing = sortControls[id] { return existing }
        let element = DiskMapAccessibilityElement { [weak self] in
            guard let self, let table = self.table, table.isEnabled,
                  let column = table.tableColumn(withIdentifier: id), !column.isHidden else { return }
            self.onSort(column)
        }
        element.setAccessibilityRole(.button)
        element.setAccessibilityParent(self)
        sortControls[id] = element
        return element
    }
}
