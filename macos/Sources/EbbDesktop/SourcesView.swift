import EbbCore
import SwiftUI

struct SourcesView: View {
    @ObservedObject var store: EbbStore
    @AppStorage("sources.packages") private var packages = false

    var body: some View {
        WorkspaceScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    EbbPageHeading(title: "Sources", subtitle: "Which folders hold the space, which tool or app put it there, and what kind it is.")
                    HStack(spacing: 2) {
                        Button("Flows") { packages = false }.buttonStyle(EbbButtonStyle(tone: packages ? .quiet : .secondary))
                        Button("Packages") { packages = true }.buttonStyle(EbbButtonStyle(tone: packages ? .secondary : .quiet))
                    }.padding(3).background(EbbTheme.selected).clipShape(RoundedRectangle(cornerRadius: 8))
                }
                if packages {
                    if let inventory = store.packages {
                        Text("\(inventory.projects) \(inventory.projects == 1 ? "project" : "projects") · \(DiskFormat.bytes(inventory.nodeModules)) in node_modules · \(DiskFormat.bytes(inventory.cacheBytes)) in package caches")
                            .font(EbbTheme.body(13)).foregroundStyle(EbbTheme.secondary)
                        EbbCard {
                            HStack {
                                Text("Packages across projects").font(EbbTheme.strong(15))
                                Spacer()
                                Text("Copies / total size").font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
                            }
                            ForEach(inventory.packages) { package in
                                DisclosureGroup {
                                    ForEach(package.projects, id: \.self) { path in
                                        Button { Task { await store.openFolder(path) } } label: {
                                            HStack { Text(path).font(EbbTheme.mono(10)).lineLimit(1).truncationMode(.middle); Spacer(); Image(systemName: "arrow.up.right") }
                                        }.buttonStyle(EbbButtonStyle(tone: .quiet))
                                    }
                                } label: {
                                    HStack {
                                        Text(package.name).font(EbbTheme.strong(13))
                                        Spacer()
                                        Text("\(package.copies) \(package.copies == 1 ? "copy" : "copies")").foregroundStyle(EbbTheme.muted)
                                        Text(DiskFormat.bytes(package.bytes)).font(EbbTheme.strong(12)).frame(width: 85, alignment: .trailing)
                                    }.font(EbbTheme.body(12))
                                }
                            }
                            if inventory.packages.isEmpty { Text("No project packages in this scan.").foregroundStyle(EbbTheme.muted) }
                        }
                        if !inventory.cache.isEmpty {
                            EbbCard {
                                Text("Cached packages").font(EbbTheme.strong(15))
                                ForEach(inventory.cache) { cached in
                                    HStack {
                                        Text(cached.name).font(EbbTheme.body(12))
                                        Spacer()
                                        Text((cached.versions ?? []).joined(separator: ", ")).font(EbbTheme.mono(10)).foregroundStyle(EbbTheme.muted).lineLimit(1)
                                        Text(DiskFormat.bytes(cached.bytes)).font(EbbTheme.body(12)).frame(width: 85, alignment: .trailing)
                                    }
                                }
                            }
                        }
                    }
                } else if let graph = store.sources {
                    EbbCard {
                        HStack {
                            Text("Where the space comes from").font(EbbTheme.strong(15))
                            Spacer()
                            Text(DiskFormat.bytes(graph.total)).font(EbbTheme.body(12)).foregroundStyle(EbbTheme.muted)
                            ChartExpandButton(chart: .sources) { store.expandedChart = .sources }
                        }
                        Text("Open a folder from Places. Hover a group to trace its links.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                        SourceFlowView(graph: graph) { path in Task { await store.openFolder(path) } }.frame(height: max(430, CGFloat((0..<3).map { column in graph.nodes.filter { $0.column == column }.count }.max() ?? 1) * 64 + 50))
                    }
                    EbbCard {
                        HStack {
                            Text("Owner").font(EbbTheme.strong(12)).frame(maxWidth: .infinity, alignment: .leading)
                            Text("Kind").font(EbbTheme.strong(12)).frame(maxWidth: .infinity, alignment: .leading)
                            Text("Size").font(EbbTheme.strong(12)).frame(width: 90, alignment: .trailing)
                        }
                        ForEach(Array(graph.links.filter { $0.to.hasPrefix("k:") }.enumerated()), id: \.offset) { _, link in
                            HStack {
                                Text(String(link.from.dropFirst(2))).frame(maxWidth: .infinity, alignment: .leading)
                                Text(EbbCategory.title(String(link.to.dropFirst(2)))).foregroundStyle(EbbTheme.secondary).frame(maxWidth: .infinity, alignment: .leading)
                                Text(DiskFormat.bytes(link.bytes)).monospacedDigit().frame(width: 90, alignment: .trailing)
                            }.font(EbbTheme.body(12)).padding(.vertical, 3)
                        }
                    }
                } else if store.loading { ProgressView("Reading sources…") }
                else { Text("Sources appear after a scan.").foregroundStyle(EbbTheme.muted) }
            }.padding(22)
        }
    }
}
