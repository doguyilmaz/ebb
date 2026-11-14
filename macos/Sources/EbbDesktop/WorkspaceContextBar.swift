import SwiftUI

struct WorkspaceContextBar: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    @State private var showingDetails = false

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    private var active: Bool { store.scanRunning || live.command.isPending }
    private var root: String {
        if case .starting(_, let root) = live.command { return root }
        return (store.status?.scan.running == true ? store.status?.scan.root : nil) ?? store.status?.last?.root ?? store.status?.defaultRoot ?? ""
    }
    private var subtitle: String {
        if live.command == .stopping { return "Stopping scan…" }
        if active {
            switch live.progress?.phase {
            case "checking-changes": return "Checking for changes…"
            case "analyzing": return "Preparing your results…"
            default:
                if let progress = live.progress { return "Scanning · \(progress.files.formatted()) files" }
                if case .starting(.changes, _) = live.command { return "Checking for changes…" }
                return "Starting full scan…"
            }
        }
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
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 7) {
                        Text(DiskFormat.locationName(root)).font(.system(size: 15, weight: .semibold))
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(EbbTheme.muted)
                    }
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(live.notice == nil ? EbbTheme.muted : EbbTheme.orange).monospacedDigit()
                }.lineLimit(1).truncationMode(.middle)
                Spacer(minLength: 0)
            }.frame(width: 390, height: 38).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Scan details and location")
            .accessibilityLabel(DiskFormat.locationName(root) + ". " + subtitle)
            .popover(isPresented: $showingDetails, arrowEdge: .bottom) { ScanDetailsView(store: store, root: root) }
    }
}
