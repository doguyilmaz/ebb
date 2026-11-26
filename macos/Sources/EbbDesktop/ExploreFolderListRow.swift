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
    var allowsLiveFileActions = true
    let open: () -> Void
    @FocusState private var focusedControl: Control?
    private var protection: CleanupProtection? { node.cleanupProtection }

    private enum Control { case open, cleanup }

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            Button(action: open) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: node.isMapSummary ? "list.bullet" : node.kind == 0 ? "folder.fill" : "doc.fill")
                        .foregroundStyle(color).font(.system(size: 18)).frame(width: 24, height: 22)
                    VStack(alignment: .leading, spacing: 7) {
                        HStack(spacing: 6) {
                            Text(node.mapTitle).font(.system(size: 15, weight: .medium))
                                .lineLimit(2).truncationMode(.middle).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                            Spacer(minLength: 0)
                            if node.kind == 0 || node.isMapSummary { Image(systemName: "chevron.right").font(.system(size: 11, weight: .medium)).foregroundStyle(EbbTheme.muted) }
                        }
                        HStack(spacing: 7) {
                            Text(node.isMapSummary ? "Browse contents" : node.kind == 0 ? "\(node.files.formatted()) \(node.files == 1 ? "file" : "files")" : "File").lineLimit(1)
                            if !node.isMapSummary {
                                Text("·").accessibilityHidden(true)
                                Text(fraction.formatted(.percent.precision(.fractionLength(0...1)))).monospacedDigit().fixedSize()
                            }
                            Spacer(minLength: 0)
                            Text(DiskFormat.bytes(value)).font(.system(size: 13, weight: .medium)).foregroundStyle(EbbTheme.ink).monospacedDigit().fixedSize()
                        }.font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                    }
                }.frame(maxWidth: .infinity).contentShape(Rectangle())
            }.buttonStyle(.plain).focused($focusedControl, equals: .open).modifier(QuietFocusStyle())
                .help(node.isMapSummary ? "Chart summary · browse the real folder contents" : path)
            if let protection, !selected {
                Image(systemName: CleanupProtection.symbol).foregroundStyle(EbbTheme.secondary).frame(width: 18, height: 18)
                    .accessibilityLabel(protection.title).help(protection.explanation)
            } else if !node.isMapSummary {
                EbbCheckBox(title: (protection != nil ? "Remove from cleanup selection: " : "Select ") + node.name, isOn: $selected).frame(width: 18)
                    .disabled(!allowsLiveFileActions && !selected)
                    .focused($focusedControl, equals: .cleanup)
            }
            else { Color.clear.frame(width: 18, height: 18).accessibilityHidden(true) }
        }.padding(.horizontal, 8).padding(.vertical, 10).frame(minHeight: 64)
            .background {
                DiskMapRowHighlight(item: DiskMapHoverItem(node: node, path: path), state: hoverState, context: hoverContext,
                    selected: selected && !node.isMapSummary, color: color, keyboardFocused: focusedControl != nil)
            }
            .contentShape(Rectangle())
    }
}
