import SwiftUI

struct ScanWelcomeView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    private var actionTitle: String {
        if live.command == .stopping { return "Stopping…" }
        if live.command.isPending { return "Starting…" }
        return store.scanRunning ? "Stop scan" : "Start scan"
    }

    private var feedback: String {
        if let activity = live.activityTitle(isRunning: store.scanRunning) { return activity }
        if let notice = live.notice { return notice.summary }
        return live.stopped ? "Scan stopped" : "Scanning never removes files."
    }

    var body: some View {
        VStack(spacing: 24) {
            Image(nsImage: NSApplication.shared.applicationIconImage).resizable().interpolation(.high).frame(width: 88, height: 88)
            VStack(spacing: 10) {
                Text("See what is taking up space.").font(.system(size: 28, weight: .medium))
                Text("Scan your Mac, find the files you no longer need,\nand review what to remove.")
                    .font(.system(size: 15)).foregroundStyle(EbbTheme.muted).multilineTextAlignment(.center).lineSpacing(4)
            }
            HStack(spacing: 12) {
                Button("Choose a location…") { store.showStoragePicker = true }
                    .controlSize(.large).disabled(store.working)
                Button {
                    Task {
                        if store.scanRunning { await store.stopScan() }
                        else { await store.scan(full: true) }
                    }
                } label: {
                    Text(actionTitle).frame(width: 82)
                }.buttonStyle(.borderedProminent).controlSize(.large)
                    .tint(store.scanRunning ? EbbTheme.warningFill : EbbTheme.tideFill)
                    .disabled(live.command.isPending || store.busyAction != nil || (!store.scanRunning && store.working))
            }
            Text(feedback).font(.system(size: 13)).monospacedDigit().lineLimit(1)
                .foregroundStyle(live.notice == nil ? EbbTheme.muted : EbbTheme.orange)
                .frame(height: 16)
        }.frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
