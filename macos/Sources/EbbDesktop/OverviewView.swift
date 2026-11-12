import EbbCore
import SwiftUI

struct OverviewView: View {
    @ObservedObject var store: EbbStore

    var body: some View {
        if let snapshot = store.status?.last, let disk = store.volume {
            GeometryReader { geometry in
                WorkspaceScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Space overview").font(.system(size: 24, weight: .semibold))
                                Text("See what is here. Decide what stays.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted)
                            }
                            Spacer()
                            Menu {
                                ForEach(store.presets.filter { $0.bytes > 0 }) { preset in
                                    Button(preset.title + " · " + DiskFormat.bytes(preset.bytes)) { Task { await store.plan(.init(preset: preset.id, source: "ui")) } }
                                }
                            } label: { Label("Quick cleanups", systemImage: "sparkles") }.fixedSize().disabled(store.working || store.presets.allSatisfy { $0.bytes == 0 })
                        }.padding(.bottom, 2)
                        HStack(alignment: .top, spacing: 16) {
                            DashboardStorageView(store: store, disk: disk, snapshot: snapshot).frame(height: 320)
                            DashboardCleanupView(store: store).frame(height: 320)
                        }
                        HStack(alignment: .top, spacing: 16) {
                            DashboardMapView(store: store, snapshot: snapshot).frame(width: max(300, (geometry.size.width - 60) * 0.56))
                            AgeChartView(buckets: store.ages?.buckets ?? [], expand: { store.expandedChart = .ages })
                        }
                        HStack(alignment: .top, spacing: 16) {
                            DashboardCategoriesView(store: store)
                            EbbCard {
                                HStack {
                                    Text("Since the previous scan").font(.system(size: 14, weight: .semibold))
                                    Spacer()
                                    Button { store.section = .history } label: { Image(systemName: "arrow.up.right") }.buttonStyle(.borderless).foregroundStyle(EbbTheme.rose).accessibilityLabel("View scan history")
                                }
                                if let diff = store.latestDiff { HistoryChanges(diff: diff, open: { path in Task { await store.openFolder(path) } }) }
                                else if store.loading { Text("Comparing with the previous scan…").font(.callout).foregroundStyle(EbbTheme.muted) }
                                else { Text("A second scan will show what grew and what shrank.").font(.callout).foregroundStyle(EbbTheme.muted) }
                            }
                        }
                    }.padding(22)
                }
            }
        } else if store.loading {
            ProgressView("Reading the last scan…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            EmptyState(title: "Make room for what matters", message: "Scan a folder or this Mac to see your space and review cleanup opportunities.", symbol: "internaldrive") {
                HStack {
                    Button("Choose a folder…") { Task { await store.browseForScan() } }
                    Button("Scan this Mac") { Task { await store.scan() } }.buttonStyle(EbbButtonStyle(tone: .primary))
                }.disabled(store.working)
            }
        }
    }
}
