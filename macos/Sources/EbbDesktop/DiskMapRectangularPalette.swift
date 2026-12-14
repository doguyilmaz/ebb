import AppKit

struct DiskMapRectangularPalette {
    private enum Treatment: Hashable {
        case folder, topLevel, file(Int), summary
    }

    private struct Key: Hashable {
        let branch: Int
        let folder: Int?
        let treatment: Treatment
    }

    // Keep the first groups familiar, then spread sibling tints across the palette.
    private static let folderAccents = [0, 1, 2, 4, 3, 6, 8, 11, 5, 7, 9, 10]
    private static let fileShades: [CGFloat] = [0.03, 0.22, 0.11, 0.32, 0.06, 0.18]
    private var fills: [Key: NSColor] = [:]
    private let mode: ExplorerMode

    init(mode: ExplorerMode) { self.mode = mode }

    mutating func fill(for region: DiskMapRegion) -> NSColor {
        let part = region.part
        let treatment: Treatment
        if part.node.kind >= 3 {
            guard part.depth > 1, part.node.isMapSummary else {
                return EbbTheme.nativePalette[7].blended(withFraction: 0.72, of: EbbTheme.nativePanel) ?? EbbTheme.nativePanel
            }
            treatment = .summary
        } else if region.isBranch {
            treatment = .folder
        } else if part.depth == 1 {
            treatment = .topLevel
        } else {
            treatment = .file(part.siblingIndex % Self.fileShades.count)
        }
        let folder = part.nestedFolderSlot.map { $0 % Self.folderAccents.count }
        let key = Key(branch: part.colorIndex, folder: folder, treatment: treatment)
        if let fill = fills[key] { return fill }

        let branch = EbbTheme.nativeMapBranchColor(part.colorIndex, mode: mode)
        let base = folder.map {
            let accent = EbbTheme.nativeMapBranchColor(part.colorIndex + Self.folderAccents[$0], mode: mode)
            return branch.blended(withFraction: 0.76, of: accent) ?? branch
        } ?? branch
        let fill: NSColor
        switch treatment {
        case .folder:
            fill = againstPanel(base, fraction: folder == nil ? 0.72 : 0.52)
        case .topLevel:
            fill = againstPanel(base, fraction: 0.06)
        case .summary:
            fill = againstPanel(base, fraction: 0.62)
        case .file(let index):
            fill = againstPanel(base, fraction: Self.fileShades[index])
        }
        fills[key] = fill
        return fill
    }

    private func againstPanel(_ color: NSColor, fraction: CGFloat) -> NSColor {
        color.blended(withFraction: fraction, of: EbbTheme.nativePanel) ?? color
    }
}
