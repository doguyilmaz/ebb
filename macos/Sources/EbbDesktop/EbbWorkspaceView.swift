import EbbCore
import SwiftUI

struct EbbWorkspaceView: View {
    @ObservedObject var store: EbbStore

    var body: some View {
        VStack(spacing: 0) {
            chrome
            tabs
            if let warning = store.eventWarning {
                HStack {
                    Image(systemName: "wifi.exclamationmark")
                    Text(warning).font(EbbTheme.body(12))
                    Spacer()
                    Button("Reconnect") { Task { await store.reconnect() } }
                }.padding(.horizontal, 22).padding(.vertical, 8).background(EbbTheme.paleOrange)
            }
            if !store.pendingPlans.isEmpty {
                HStack {
                    Image(systemName: "checklist")
                    Text("\(store.pendingPlans.count) cleanup \(store.pendingPlans.count == 1 ? "plan is" : "plans are") waiting for approval")
                    Spacer()
                    Menu("Review") {
                        ForEach(store.pendingPlans) { plan in
                            Button(DiskFormat.bytes(plan.bytes)) { store.reviewExternal(plan) }
                        }
                    }.fixedSize()
                }.padding(.horizontal, 22).padding(.vertical, 8).background(EbbTheme.panel)
            }
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            if !store.selectedPaths.isEmpty || !store.selectedFindings.isEmpty { EbbSelectionTray(store: store) }
            statusBar
        }.font(EbbTheme.body()).foregroundStyle(EbbTheme.ink).background(EbbTheme.paper)
            .buttonStyle(EbbButtonStyle()).tint(EbbTheme.ink)
    }

    private var chrome: some View {
        HStack(spacing: 14) {
            HStack(spacing: 7) {
                Image(nsImage: NSApplication.shared.applicationIconImage).resizable().frame(width: 22, height: 22)
                Text("ebb").font(EbbTheme.strong(16))
            }
            Rectangle().fill(EbbTheme.line).frame(width: 1, height: 18)
            Text(store.status?.last.map { URL(fileURLWithPath: $0.root).lastPathComponent } ?? "This Mac")
                .font(EbbTheme.strong(12)).lineLimit(1).truncationMode(.middle)
            if store.scanRunning {
                ScanIndicator(state: store.liveScan)
            } else if let last = store.status?.last {
                Text("Scanned \(DiskFormat.date(last.time))").font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted).lineLimit(1)
            }
            Spacer(minLength: 5)
            if let action = store.busyAction {
                ProgressView().controlSize(.small)
                Text(action).font(EbbTheme.body(11)).foregroundStyle(EbbTheme.muted)
            }
            Button { store.showCommands.toggle() } label: {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass")
                    Text("Go to…").foregroundStyle(EbbTheme.muted)
                    Text("⌘K").font(EbbTheme.mono(10)).foregroundStyle(EbbTheme.muted)
                }
            }.popover(isPresented: $store.showCommands, arrowEdge: .bottom) { EbbCommandPalette(store: store) }
            Button { store.showHelp = true } label: { Image(systemName: "questionmark.circle") }
                .buttonStyle(EbbButtonStyle(tone: .quiet)).accessibilityLabel("Help and Full Disk Access")
            Button { Task { await store.refresh() } } label: { Image(systemName: "arrow.clockwise") }
                .buttonStyle(EbbButtonStyle(tone: .quiet)).help("Refresh · ⌘R").accessibilityLabel("Refresh")
            if store.scanRunning {
                Button("Stop scan") { Task { await store.stopScan() } }
            } else {
                Menu {
                    Button("Scan this Mac") { Task { await store.scan() } }
                    Button("Scan everything again") { Task { await store.scan(root: store.status?.last?.root, full: true) } }
                    Button("Choose a folder…") { Task { await store.browseForScan() } }
                } label: { Label(store.status?.last == nil ? "Scan this Mac" : "Scan again", systemImage: "arrow.clockwise") }
                    .menuStyle(.borderlessButton).font(EbbTheme.strong(12)).fixedSize().disabled(store.working)
            }
        }.padding(.leading, 80).padding(.trailing, 20).frame(height: 52).background(EbbTheme.panel)
    }

    private var tabs: some View {
        HStack(spacing: 2) {
            ForEach(Array(SidebarSection.allCases.enumerated()), id: \.element) { index, section in
                Button { store.section = section } label: {
                    HStack(spacing: 6) {
                        Image(systemName: section.symbol).font(.system(size: 12))
                        Text(section.rawValue).font(EbbTheme.body(12))
                        if section == .findings && !store.findings.isEmpty {
                            Text("\(store.findings.count)").font(EbbTheme.mono(9)).foregroundStyle(EbbTheme.muted)
                        }
                    }.padding(.horizontal, 11).frame(height: 36)
                        .foregroundStyle(store.section == section ? EbbTheme.ink : EbbTheme.muted)
                        .background(store.section == section ? EbbTheme.panel : .clear)
                        .overlay(alignment: .bottom) { Rectangle().fill(store.section == section ? EbbTheme.ink : .clear).frame(height: 2) }
                }.buttonStyle(.plain).keyboardShortcut(KeyEquivalent(Character(String(index + 1))), modifiers: .command)
                    .accessibilityValue(store.section == section ? "Selected" : "")
            }
            Spacer(minLength: 0)
        }.padding(.horizontal, 14).background(EbbTheme.raised)
            .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
            .overlay(alignment: .bottom) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
    }

    private var statusBar: some View {
        HStack(spacing: 8) {
            if store.loading { ProgressView().controlSize(.mini) }
            Text(store.section == .explore ? store.path : store.status?.last?.root ?? "Ready to scan")
                .font(EbbTheme.mono(10)).lineLimit(1).truncationMode(.middle).textSelection(.enabled)
            Spacer()
            if let last = store.status?.last {
                Text("\(last.files.formatted()) files").font(EbbTheme.body(10))
                Circle().fill(EbbTheme.line).frame(width: 3, height: 3)
                Text("\(DiskFormat.bytes(last.free)) free").font(EbbTheme.body(10)).monospacedDigit()
            }
            if store.status?.sandboxed == true { Text("Demo").font(EbbTheme.strong(10)).foregroundStyle(EbbTheme.tide) }
        }.foregroundStyle(EbbTheme.muted).padding(.horizontal, 18).frame(height: 27).background(EbbTheme.panel)
            .overlay(alignment: .top) { Rectangle().fill(EbbTheme.line).frame(height: 1) }
    }

    @ViewBuilder private var content: some View {
        switch store.section {
        case .overview: OverviewView(store: store)
        case .explore: ExploreView(store: store)
        case .findings: FindingsView(store: store)
        case .apps: InstalledAppsView(store: store)
        case .duplicates: DuplicatesView(store: store)
        case .sources: SourcesView(store: store)
        case .history: HistoryView(store: store)
        case .activity: ActivityView(store: store)
        case .settings: PreferencesView(store: store)
        }
    }
}
