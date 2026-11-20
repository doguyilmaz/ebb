import SwiftUI

struct ScanDetailsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    let root: String

    init(store: EbbStore, root: String) { self.store = store; live = store.liveScan; self.root = root }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(DiskFormat.locationName(root)).font(.system(size: 18, weight: .semibold))
            Text(root).font(EbbTheme.mono(12)).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
            if store.scanRunning || live.command.isPending {
                ProgressView().progressViewStyle(.linear).tint(EbbTheme.tide)
                Text(live.progress?.phase == "checking-changes" ? "Checking the macOS change history" : live.progress?.phase == "analyzing" ? "Finding files to review and saving your results" : "Reading files and folders")
                    .font(.system(size: 14, weight: .medium))
                if let progress = live.progress {
                    HStack(spacing: 18) {
                        Text("\(progress.files.formatted()) files")
                        Text("\(progress.dirs.formatted()) folders")
                        Text(DiskFormat.bytes(progress.bytes))
                    }.font(.system(size: 13)).monospacedDigit()
                    Text(progress.path).font(EbbTheme.mono(12)).foregroundStyle(EbbTheme.muted).lineLimit(3).truncationMode(.middle)
                }
            } else if let notice = live.notice {
                Text(notice.title).font(.system(size: 15, weight: .semibold))
                Text(notice.detail).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            } else if live.stopped {
                Text("Scan stopped").font(.system(size: 15, weight: .semibold))
                Text(store.status?.last == nil ? "Start a new scan when you are ready." : "Your previous completed scan is still available. The interrupted scan did not replace it.").font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            } else if let last = store.status?.last {
                let summary = ScanSummary(last)
                Text(summary.title).font(.system(size: 15, weight: .semibold))
                Text(summary.explanation).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                Text(summary.detail).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
            } else {
                Text("Scan this location to see what is taking up space. Nothing is removed by scanning.").font(.system(size: 14))
            }
            Divider()
            Button("Check for changes") { Task { await store.scan(root: root, full: false) } }
                .disabled(store.working || store.status?.last == nil)
            Text("Checks folders reported as changed by macOS. Scan reads the whole location.").font(.system(size: 13)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
        }.padding(20).frame(width: 360).foregroundStyle(EbbTheme.ink).buttonStyle(.bordered)
            .modifier(PopoverInitialFocusReset())
    }
}
