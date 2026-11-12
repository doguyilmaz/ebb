import EbbCore
import SwiftUI

struct ExploreFolderList: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: ExploreState
    let root: DiskNode
    let unique: Bool
    let age: Bool
    let now: Double
    let open: (String) -> Void
    private var children: [(offset: Int, element: DiskNode)] {
        Array((root.children ?? []).enumerated()).filter { $0.element.kind < 3 && (state.filter.isEmpty || $0.element.name.localizedCaseInsensitiveContains(state.filter)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Inside this folder").font(.system(size: 13, weight: .semibold))
                Spacer()
                Text("\(children.count)").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
            }
            EbbSearchField(prompt: "Find a folder or file", text: $state.filter)
            WorkspaceScrollView {
                LazyVStack(spacing: 5) {
                    ForEach(children, id: \.element.id) { index, node in
                        let path = URL(fileURLWithPath: store.path).appendingPathComponent(node.name).path
                        let value = unique ? node.unique : node.alloc
                        let fraction = Double(value) / Double(max(1, unique ? root.unique : root.alloc))
                        let color = age ? EbbTheme.ageColor(modified: node.modified, now: now) : EbbTheme.palette[index % EbbTheme.palette.count]
                        HStack(alignment: .top, spacing: 9) {
                            EbbCheckBox(title: "Select \(node.name)", isOn: Binding(get: { store.selectedPaths.contains(path) }, set: { _ in store.togglePath(path) })).padding(.top, 3)
                            Button {
                                if node.kind == 0 { open(path) } else { state.inspectedPath = path }
                            } label: {
                                VStack(alignment: .leading, spacing: 7) {
                                    HStack(spacing: 6) {
                                        Circle().fill(color).frame(width: 6, height: 6)
                                        Text(node.name).font(.system(size: 13, weight: .medium)).lineLimit(1).truncationMode(.middle)
                                        Spacer(minLength: 4)
                                        Text(DiskFormat.bytes(value)).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).monospacedDigit()
                                    }
                                    GeometryReader { geometry in
                                        Capsule().fill(color.opacity(0.1))
                                        Capsule().fill(color.opacity(0.75)).frame(width: geometry.size.width * min(1, max(0, fraction)))
                                    }.frame(height: 3)
                                    Text("\(fraction.formatted(.percent.precision(.fractionLength(0...1)))) · \(node.kind == 0 ? "\(node.files.formatted()) \(node.files == 1 ? "file" : "files")" : "File")")
                                        .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                                }.padding(.vertical, 7).contentShape(Rectangle())
                            }.buttonStyle(.plain).help(path)
                        }
                    }
                    if children.isEmpty { Text("No matching items.").font(.callout).foregroundStyle(EbbTheme.muted).padding(.vertical, 20) }
                }.padding(.trailing, 20)
            }
            Button { state.inspectedPath = store.path } label: {
                HStack { Label("Folder details", systemImage: "info.circle"); Spacer(); Image(systemName: "arrow.up.right") }.font(.system(size: 13))
            }.buttonStyle(.borderless).foregroundStyle(EbbTheme.blue)
        }.padding(17).frame(width: 312, alignment: .topLeading).frame(maxHeight: .infinity)
            .background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 13))
    }
}
