import EbbCore
import SwiftUI

struct OverviewView: View {
    @ObservedObject var store: EbbStore
    private var categories: [(name: String, bytes: UInt64)] {
        Dictionary(grouping: store.findings.filter { !$0.actions.isEmpty }, by: \.category)
            .map { (name: $0.key, bytes: $0.value.reduce(0) { $0 + $1.bytes }) }.sorted { $0.bytes > $1.bytes }
    }

    var body: some View {
        if let last = store.status?.last, let disk = store.volume {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(alignment: .bottom) {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("Free on this Mac").font(EbbTheme.body(13)).foregroundStyle(EbbTheme.secondary)
                                if Double(disk.free) / Double(max(1, disk.capacity)) < 0.1 { EbbBadge(text: "Low on space", color: EbbTheme.warning) }
                            }
                            Text(DiskFormat.bytes(disk.free)).font(EbbTheme.number(48)).tracking(-1.8).monospacedDigit()
                            Text("of \(DiskFormat.bytes(disk.capacity)) · \(Int((1 - Double(disk.free) / Double(max(1, disk.capacity))) * 100))% used")
                                .font(EbbTheme.body(12)).foregroundStyle(EbbTheme.secondary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 7) {
                            Button { store.findingCategory = nil; store.section = .findings } label: {
                                HStack { Text("Review \(DiskFormat.bytes(store.reclaimable)) you can clean"); Image(systemName: "arrow.right") }
                            }.buttonStyle(EbbButtonStyle(tone: .primary))
                            Text("\(store.findings.count) findings, each with why and what removing it costs")
                                .font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
                        }
                    }
                    HStack(spacing: 12) {
                        kpi("Used", value: DiskFormat.bytes(disk.used), detail: "Space on this disk")
                        kpi("Can be cleaned", value: DiskFormat.bytes(store.reclaimable), detail: "Rebuilds itself or you check first", swatch: true)
                        kpi("Not visible", value: DiskFormat.bytes(disk.notVisible), detail: disk.fullDiskAccess ? "Full Disk Access is on" : "Full Disk Access shows more")
                        kpi("Files read", value: last.files.formatted(), detail: "\(last.dirs.formatted()) folders in the last scan")
                    }
                    VolumeBarView(disk: disk, apps: store.overviewChildren.first(where: { $0.name == "Applications" })?.alloc ?? 0, cleanable: store.reclaimable)
                    HStack(alignment: .top, spacing: 16) {
                        categoryCard
                        AgeChartView(buckets: store.ages?.buckets ?? [])
                    }
                    if !store.presets.filter({ $0.bytes > 0 }).isEmpty {
                        Text("Quick cleanups").font(EbbTheme.strong(15))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 200))], alignment: .leading, spacing: 12) {
                            ForEach(store.presets.filter { $0.bytes > 0 }) { preset in
                                Button { Task { await store.plan(.init(preset: preset.id, source: "ui")) } } label: {
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(DiskFormat.bytes(preset.bytes)).font(EbbTheme.number(24))
                                        Text(preset.title).font(EbbTheme.strong(13))
                                        EbbBadge(text: preset.maxSafety)
                                    }.padding(16).frame(maxWidth: .infinity, alignment: .leading)
                                        .background(EbbTheme.panel).clipShape(RoundedRectangle(cornerRadius: 11))
                                        .overlay(RoundedRectangle(cornerRadius: 11).stroke(EbbTheme.line, lineWidth: 1))
                                }.buttonStyle(.plain).disabled(store.working)
                            }
                        }
                    }
                    if let diff = store.latestDiff {
                        EbbCard {
                            HStack {
                                Text("Since the previous scan").font(EbbTheme.strong(15))
                                Spacer()
                                Button("All history →") { store.section = .history }
                            }
                            HistoryChanges(diff: diff, open: { path in Task { await store.openFolder(path) } })
                        }
                    }
                    EbbCard {
                        HStack {
                            Text("Largest findings").font(EbbTheme.strong(15))
                            Spacer()
                            Button("All findings →") { store.findingCategory = nil; store.section = .findings }.buttonStyle(EbbButtonStyle(tone: .quiet))
                        }
                        ForEach(store.findings.prefix(6)) { finding in
                            Button { store.findingCategory = nil; store.findingsState.expanded.insert(finding.id); store.section = .findings } label: {
                                HStack(spacing: 12) {
                                    Text(DiskFormat.bytes(finding.bytes)).font(EbbTheme.strong(12)).frame(width: 90, alignment: .leading)
                                    Text(finding.title).font(EbbTheme.body(13)).lineLimit(1)
                                    Spacer()
                                    EbbBadge(text: finding.safety)
                                }.padding(.vertical, 5).contentShape(Rectangle())
                            }.buttonStyle(.plain)
                        }
                    }
                }.padding(22).frame(maxWidth: 1240)
            }
        } else if store.loading {
            ProgressView("Reading the last scan…").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            EmptyState(title: "See where your space goes", message: "Scan this Mac or choose a folder. Review what ebb finds before cleaning anything.", symbol: "internaldrive") {
                HStack {
                    Button("Choose a folder…") { Task { await store.browseForScan() } }
                    Button("Scan this Mac") { Task { await store.scan() } }.buttonStyle(EbbButtonStyle(tone: .primary))
                }.disabled(store.working)
            }
        }
    }

    private var categoryCard: some View {
        EbbCard {
            Text("What can be cleaned").font(EbbTheme.strong(15))
            Text("By kind. Select one to see its findings.").font(EbbTheme.body(12)).foregroundStyle(EbbTheme.secondary)
            ForEach(categories.prefix(7), id: \.name) { category in
                Button { store.findingCategory = category.name; store.section = .findings } label: {
                    HStack(spacing: 10) {
                        Text(EbbCategory.title(category.name)).font(EbbTheme.body(12)).lineLimit(1).frame(width: 125, alignment: .leading)
                        GeometryReader { geometry in
                            RoundedRectangle(cornerRadius: 3).fill(EbbTheme.palette[2])
                                .frame(width: geometry.size.width * Double(category.bytes) / Double(max(1, categories.first?.bytes ?? 1)))
                        }.frame(height: 13)
                        Text(DiskFormat.bytes(category.bytes)).font(EbbTheme.body(11)).monospacedDigit().frame(width: 65, alignment: .trailing)
                    }.padding(.vertical, 4).contentShape(Rectangle())
                }.buttonStyle(.plain)
            }
            if categories.isEmpty { Text("Nothing to clean right now.").foregroundStyle(EbbTheme.muted) }
        }.frame(maxWidth: .infinity)
    }

    private func kpi(_ label: String, value: String, detail: String, swatch: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(EbbTheme.body(12)).foregroundStyle(EbbTheme.secondary)
            HStack(spacing: 7) {
                if swatch { RoundedRectangle(cornerRadius: 2).fill(EbbTheme.palette[2]).frame(width: 9, height: 9) }
                Text(value).font(EbbTheme.number(25)).lineLimit(1).minimumScaleFactor(0.7).monospacedDigit()
            }
            Text(detail).font(EbbTheme.body(10)).foregroundStyle(EbbTheme.muted).lineLimit(1)
        }.padding(16).frame(maxWidth: .infinity, alignment: .leading).background(EbbTheme.panel)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(EbbTheme.line, lineWidth: 1))
    }
}
