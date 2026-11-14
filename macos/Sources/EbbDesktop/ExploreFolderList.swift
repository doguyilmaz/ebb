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
        Array((root.children ?? []).enumerated()).filter { ($0.element.kind < 3 || $0.element.isMapSummary) && (state.filter.isEmpty || $0.element.mapTitle.localizedCaseInsensitiveContains(state.filter)) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("Contents").font(.system(size: 14, weight: .semibold))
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
                        if node.isMapSummary {
                            Button { let folder = store.path; Task { await store.showFolderContents(folder) } } label: {
                                HStack(spacing: 9) {
                                    Image(systemName: "list.bullet").frame(width: 18).foregroundStyle(EbbTheme.muted)
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack { Text(node.mapTitle).font(.system(size: 14, weight: .medium)); Spacer(); Text(DiskFormat.bytes(value)).font(.system(size: 13)).monospacedDigit() }
                                        Text("Browse folder contents").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                                    }
                                }.padding(.vertical, 10).contentShape(Rectangle())
                            }.buttonStyle(.plain).help("This is a chart summary. Browse the real contents of this folder.")
                        } else {
                        HStack(alignment: .top, spacing: 9) {
                            EbbCheckBox(title: "Select \(node.name)", isOn: Binding(get: { store.selectedPaths.contains(path) }, set: { _ in store.togglePath(path) })).padding(.top, 3)
                            Button {
                                if node.kind == 0 { open(path) } else { state.inspectedPath = path }
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack(spacing: 6) {
                                        Circle().fill(color).frame(width: 6, height: 6)
                                        Text(node.name).font(.system(size: 14, weight: .medium)).lineLimit(1).truncationMode(.middle)
                                        Spacer(minLength: 4)
                                        Text(DiskFormat.bytes(value)).font(.system(size: 13)).foregroundStyle(EbbTheme.muted).monospacedDigit()
                                    }
                                    Text("\(fraction.formatted(.percent.precision(.fractionLength(0...1)))) · \(node.kind == 0 ? "\(node.files.formatted()) \(node.files == 1 ? "file" : "files")" : "File")")
                                        .font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                                }.padding(.vertical, 7).contentShape(Rectangle())
                            }.buttonStyle(.plain).help(path)
                        }
                        }
                    }
                    if children.isEmpty { Text("No matching items.").font(.callout).foregroundStyle(EbbTheme.muted).padding(.vertical, 20) }
                }.padding(.trailing, 20)
            }
            Button { state.inspectedPath = store.path } label: {
                HStack { Label("Folder details", systemImage: "info.circle"); Spacer(); Image(systemName: "arrow.up.right") }.font(.system(size: 13))
            }.buttonStyle(.borderless).foregroundStyle(EbbTheme.blue)
        }.padding(18).frame(width: 326, alignment: .topLeading).frame(maxHeight: .infinity)
            .background(EbbTheme.panel.opacity(0.45))
            .overlay(alignment: .leading) { Rectangle().fill(EbbTheme.line.opacity(0.6)).frame(width: 0.5) }
    }
}
