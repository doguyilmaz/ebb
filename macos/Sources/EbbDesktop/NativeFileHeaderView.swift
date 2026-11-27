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
        // A column rect includes its share of the gaps, while a row label
        // starts inside the cell and has the native text field padding.
        let cellTextInset = table.intercellSpacing.width / 2 + 2
        for (index, column) in table.tableColumns.enumerated() where !column.title.isEmpty && !column.isHidden {
            let rect = convert(table.rect(ofColumn: index), from: table).insetBy(dx: cellTextInset, dy: 0)
            let active = column.identifier.rawValue == sortColumn
            let color = active ? EbbTheme.nativeTide : NSColor.secondaryLabelColor
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: 12, weight: active ? .semibold : .medium),
                .foregroundColor: color,
            ]
            let title = NSAttributedString(string: column.title, attributes: attributes)
            let titleWidth = title.size().width
            let trailing = ["size", "files"].contains(column.identifier.rawValue)
            let x: CGFloat
            if trailing { x = rect.maxX - titleWidth - NativeFileColumnLayout.numericTrailing }
            else {
                let inset = index == 0 ? NativeFileColumnLayout.nameLeading : NativeFileColumnLayout.modifiedLeading
                x = rect.minX + inset
            }
            title.draw(at: CGPoint(x: x, y: 10))
            if active {
                let arrowX = trailing ? x - 14 : x + titleWidth + 6
                let chevron = NSBezierPath()
                let outerY: CGFloat = ascending ? 19 : 15
                chevron.move(to: CGPoint(x: arrowX, y: outerY))
                chevron.line(to: CGPoint(x: arrowX + 3.5, y: ascending ? 15 : 19))
                chevron.line(to: CGPoint(x: arrowX + 7, y: outerY))
                chevron.lineWidth = 1.4
                chevron.lineCapStyle = .round
                chevron.lineJoinStyle = .round
                color.setStroke()
                chevron.stroke()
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
