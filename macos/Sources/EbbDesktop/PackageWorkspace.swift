import EbbCore
import SwiftUI

struct PackageWorkspace: View {
    @ObservedObject var store: EbbStore
    @ObservedObject var state: PackageBrowserState
    let inventory: PackageInventory
    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                metric("Projects", value: inventory.projects.formatted(), color: EbbTheme.blue)
                Divider().frame(height: 38)
                metric("Project dependencies", value: DiskFormat.bytes(inventory.nodeModules), color: EbbTheme.tide)
                Divider().frame(height: 38)
                metric("Bun cache", value: DiskFormat.bytes(inventory.cacheBytes), color: EbbTheme.orange)
            }.padding(.horizontal, 22).padding(.vertical, 16)
            Divider().opacity(0.5)
            GeometryReader { geometry in
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        VStack(alignment: .leading, spacing: 12) {
                            EbbSearchField(prompt: "Find a package, version or project", text: $state.query).frame(height: 28)
                            HStack(spacing: 10) {
                                Picker("Package source", selection: $state.scope) { ForEach(PackageScope.allCases, id: \.self) { Text($0.title).tag($0) } }.labelsHidden()
                                Picker("Sort packages", selection: $state.sort) { ForEach(PackageSort.allCases, id: \.self) { Text($0.title).tag($0) } }.labelsHidden().frame(width: 105)
                                Spacer(minLength: 0)
                            }
                            HStack {
                                Text("\(state.listing.count.formatted()) of \(state.totalCount.formatted()) records").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                                Spacer(minLength: 0)
                            }
                        }.padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 10)
                        PackageList(state: state).overlay {
                            if state.listing.isEmpty { Text(state.totalCount == 0 ? "No packages in this scan" : "No matching packages").font(.system(size: 15, weight: .medium)).foregroundStyle(EbbTheme.secondary).allowsHitTesting(false) }
                        }
                        Divider().opacity(0.5)
                        Text("The scan reports up to 200 of the largest packages per source.").font(.system(size: 13)).foregroundStyle(EbbTheme.secondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 18).padding(.vertical, 14)
                    }.frame(width: min(480, max(410, geometry.size.width * 0.43)))
                    Divider()
                    if let selected = state.selected {
                        PackageInspector(state: state, entry: selected, open: { path in Task { await store.showFolderContents(path) } }, reveal: store.reveal)
                    } else {
                        EmptyState(title: state.totalCount == 0 ? "No package dependencies found" : "No matching packages", message: state.totalCount == 0 ? "Project node_modules folders and Bun's package cache appear here after they are included in a scan." : "Search by package name, version or project location, or choose another source.", symbol: "shippingbox") { EmptyView() }
                    }
                }
            }
        }
    }
    private func metric(_ title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
            Text(value).font(.system(size: 23, weight: .medium)).monospacedDigit().foregroundStyle(color)
        }.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, title == "Projects" ? 0 : 28)
    }
}
