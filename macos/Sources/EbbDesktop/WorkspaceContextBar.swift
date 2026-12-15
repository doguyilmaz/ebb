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
    private var active: Bool { !model.statusUnavailable && (scanRunning || live.command.isPending) }
    private var root: String {
        if case .starting(_, let root) = live.command { return root }
        if !scanRunning, let location = live.displayedNotice?.contextLocation { return location }
        return (model.status?.scan.running == true || live.stopped ? model.status?.scan.root : nil) ?? model.status?.last?.root ?? model.status?.defaultRoot ?? ""
    }
    private var subtitle: String {
        if model.statusUnavailable { return "Scan status unavailable" }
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

    private var location: some View {
        HStack(spacing: 7) {
            Text(DiskFormat.locationName(root)).font(EbbTheme.heading)
            Image(systemName: "chevron.down").font(.system(size: 9, weight: .semibold)).foregroundStyle(EbbTheme.muted)
        }
    }

    private var caption: some View {
        Text(subtitle).font(.system(size: 12)).monospacedDigit()
            .foregroundStyle(live.displayedNotice == nil ? EbbTheme.muted : EbbTheme.orange)
    }

    private var detailButton: some View {
        Button { details.isShown.toggle() } label: {
            HStack(spacing: 11) {
                Group {
                    if model.statusUnavailable {
                        Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(EbbTheme.warning)
                    } else {
                        Circle().fill(active || model.status?.last != nil ? EbbTheme.tide : EbbTheme.control)
                            .frame(width: 6, height: 6)
                            .help(active ? "Scan in progress" : model.status?.last != nil ? "Saved scan available" : "No saved scan")
                    }
                }.frame(width: 18, height: 24).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 12) {
                        location
                        Spacer(minLength: 0)
                        if active {
                            caption.layoutPriority(1)
                                .transition(EbbMotion.swap(reduceMotion: reduceMotion))
                        }
                    }.frame(height: 22)
                    ZStack(alignment: .leading) {
                        if active {
                            ScanMeter(progress: live.progress, stopping: live.command == .stopping)
                                .frame(height: 6).accessibilityHidden(true)
                                .transition(EbbMotion.swap(reduceMotion: reduceMotion))
                        } else {
                            caption.transition(EbbMotion.swap(reduceMotion: reduceMotion))
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).frame(height: 17)
                }
                // On connection loss, tear down the live meter immediately, including its layer animations.
                .id(model.statusUnavailable)
            }.lineLimit(1).truncationMode(.middle)
                .frame(width: 390, height: 44).contentShape(Rectangle())
        }.buttonStyle(.plain).help(active ? "Estimated scan progress and details" : "Scan details and location")
            .accessibilityLabel(DiskFormat.locationName(root) + ". " + subtitle)
    }
}
