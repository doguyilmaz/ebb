import EbbCore
import SwiftUI

struct ExploreFolderListRow: View {
    let node: DiskNode
    let path: String
    let value: UInt64
    let fraction: Double
    let color: Color
    let hoverState: DiskMapHoverState
    let hoverContext: UUID?
    @Binding var selected: Bool
    let open: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            if !node.isMapSummary {
                EbbCheckBox(title: "Select " + node.name, isOn: $selected).frame(width: 18)
            }
            Button(action: open) {
                VStack(alignment: .leading, spacing: 7) {
                    HStack(spacing: 9) {
                        Image(systemName: node.isMapSummary ? "list.bullet" : node.kind == 0 ? "folder.fill" : "doc.fill")
                            .foregroundStyle(color).font(.system(size: 15)).frame(width: 18)
                        Text(node.mapTitle).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                        Spacer(minLength: 4)
                        Text(DiskFormat.bytes(value)).font(.system(size: 14)).monospacedDigit().fixedSize()
                    }
                    HStack(spacing: 6) {
                        Text(node.isMapSummary ? "Browse contents" : node.kind == 0 ? "\(node.files.formatted()) \(node.files == 1 ? "file" : "files")" : "File")
                        Spacer(minLength: 4)
                        Text(fraction.formatted(.percent.precision(.fractionLength(0...1))))
                    }.font(.system(size: 12)).foregroundStyle(EbbTheme.secondary)
                    GeometryReader { geometry in
                        Capsule().fill(EbbTheme.line.opacity(0.4))
                        Capsule().fill(color.opacity(0.7)).frame(width: geometry.size.width * min(1, max(0, fraction)))
                    }.frame(height: 3).accessibilityHidden(true)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain).help(node.isMapSummary ? "Chart summary · browse the real folder contents" : path)
        }.padding(.horizontal, 10).padding(.vertical, 11)
            .background { DiskMapRowHighlight(item: DiskMapHoverItem(node: node, path: path), state: hoverState, context: hoverContext, selected: selected && !node.isMapSummary, color: color) }
            .contentShape(Rectangle())
    }
}
