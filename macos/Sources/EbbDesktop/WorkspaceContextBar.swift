import SwiftUI

struct WorkspaceContextBar: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    @State private var showingDetails = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    private var connected: Bool { store.client != nil }
    private var active: Bool { store.scanRunning || live.command.isPending }
    private var root: String {
        if case .starting(_, let root) = live.command { return root }
        return (store.status?.scan.running == true ? store.status?.scan.root : nil) ?? store.status?.last?.root ?? store.status?.defaultRoot ?? ""
    }
    private var subtitle: String {
        if let activity = live.activityTitle(isRunning: store.scanRunning) { return activity }
        if let notice = live.notice { return notice.summary }
        if live.stopped { return store.status?.last == nil ? "Scan stopped" : "Scan stopped · previous results kept" }
        if let last = store.status?.last { return ScanSummary(last).title + " · " + DiskFormat.scanTime(last.time) }
        return "Scan to see what is taking up space"
    }

    var body: some View {
        Button { showingDetails.toggle() } label: {
            HStack(spacing: 11) {
                ZStack {
                    if active { ProgressView().controlSize(.small).accessibilityHidden(true) }
                    else { Circle().fill(store.status?.last == nil ? EbbTheme.control : EbbTheme.tide).frame(width: 6, height: 6) }
                }.frame(width: 18, height: 24)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(DiskFormat.locationName(root)).font(.system(size: 15, weight: .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(EbbTheme.muted)
                    }
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(live.notice == nil ? EbbTheme.muted : EbbTheme.orange).monospacedDigit()
                }.lineLimit(1).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }.frame(width: 390, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Scan details and location")
            .accessibilityLabel(DiskFormat.locationName(root) + ". " + subtitle)
            .popover(isPresented: $showingDetails, arrowEdge: .bottom) { ScanDetailsView(store: store, root: root) }
            .opacity(connected ? 1 : 0)
            .allowsHitTesting(connected)
            .accessibilityHidden(!connected)
            .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: connected)
            .onChange(of: connected) { if !$0 { showingDetails = false } }
    }
}
