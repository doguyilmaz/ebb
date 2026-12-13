import SwiftUI

struct WorkspaceContextBar: View {
    let store: EbbStore
    @StateObject private var model: WorkspaceContextModel
    @ObservedObject private var live: LiveScanState
    @ObservedObject private var details: ScanDetailsPresentation
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore) {
        self.store = store
        live = store.liveScan
        details = store.scanDetailsPresentation
        _model = StateObject(wrappedValue: WorkspaceContextModel(store: store))
    }

    private var connected: Bool { model.connected }
    private var scanRunning: Bool { model.status?.scan.running == true || live.progress != nil }
    private var active: Bool { scanRunning || live.command.isPending }
    private var root: String {
        if case .starting(_, let root) = live.command { return root }
        if !scanRunning, let location = live.displayedNotice?.contextLocation { return location }
        return (model.status?.scan.running == true || live.stopped ? model.status?.scan.root : nil) ?? model.status?.last?.root ?? model.status?.defaultRoot ?? ""
    }
    private var subtitle: String {
        if let activity = live.activityTitle(isRunning: scanRunning) {
            return model.status?.last != nil && store.canPreviewScan ? activity + " · View folders" : activity
        }
        if let notice = live.displayedNotice { return notice.summary }
        if live.stopped { return model.status?.last == nil ? "Scan stopped" : "Scan stopped · previous results kept" }
        if let summary = model.lastSummary { return summary }
        return "Scan to see what is taking up space"
    }

    var body: some View {
        detailTrigger
            .popover(isPresented: $details.isShown, arrowEdge: .bottom) {
                ScanDetailsView(store: store, root: root) {
                    details.isShown = false
                    store.showStoragePicker = true
                }
                .onExitCommand { details.isShown = false }
            }
            .opacity(connected ? 1 : 0)
            .allowsHitTesting(connected)
            .accessibilityHidden(!connected)
            .animation(EbbMotion.fade(reduceMotion: reduceMotion), value: connected)
            .onChange(of: connected) { if !$0 { details.isShown = false } }
            .onDisappear { details.isShown = false }
    }

    @ViewBuilder private var detailTrigger: some View {
        if details.isShown { detailButton.keyboardShortcut(.cancelAction) }
        else { detailButton }
    }

    private var detailButton: some View {
        Button { details.isShown.toggle() } label: {
            HStack(spacing: 11) {
                ZStack {
                    if active { ProgressView().controlSize(.small).accessibilityHidden(true) }
                    else { Circle().fill(model.status?.last == nil ? EbbTheme.control : EbbTheme.tide).frame(width: 6, height: 6) }
                }.frame(width: 18, height: 24)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 7) {
                        Text(DiskFormat.locationName(root)).font(EbbTheme.heading)
                        Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(EbbTheme.muted)
                    }
                    Text(subtitle).font(.system(size: 12)).foregroundStyle(live.displayedNotice == nil ? EbbTheme.muted : EbbTheme.orange).monospacedDigit()
                }.lineLimit(1).truncationMode(.middle).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }.frame(width: 390, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).help("Scan details and location")
            .accessibilityLabel(DiskFormat.locationName(root) + ". " + subtitle)
    }
}
