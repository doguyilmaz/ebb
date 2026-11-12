import EbbCore
import SwiftUI

struct ScanProgressPanel: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Label(live.progress?.phase == "checking-changes" ? "Checking recent changes" : live.progress?.phase == "analyzing" ? "Finishing your scan" : "Scanning your files", systemImage: "viewfinder").font(.system(size: 16, weight: .semibold))
                Spacer()
                if let progress = live.progress {
                    Text(elapsed(progress.elapsedMs)).font(.system(size: 13)).monospacedDigit().foregroundStyle(EbbTheme.muted)
                }
                Button("Stop scan") { Task { await store.stopScan() } }.disabled(store.busyAction != nil).controlSize(.large)
            }
            ProgressView().progressViewStyle(.linear).tint(EbbTheme.tide)
            HStack(spacing: 24) {
                if live.progress?.phase == "checking-changes" {
                    Text("Reading the macOS change history. A full scan starts if it is not ready.")
                } else {
                Text("\((live.progress?.files ?? 0).formatted()) files")
                Text("\((live.progress?.dirs ?? 0).formatted()) folders")
                Text("\(DiskFormat.bytes(live.progress?.bytes ?? 0)) examined")
                }
                Spacer()
                if let count = live.progress?.problems, count > 0 { Text("\(count.formatted()) unreadable").foregroundStyle(EbbTheme.warning) }
            }.font(.system(size: 14)).monospacedDigit()
            Text(live.progress?.phase == "analyzing" ? "Finding cleanup candidates and saving results…" : (live.progress?.path.isEmpty == false ? "Latest folder: " + (live.progress?.path ?? "") : "Preparing the scan…"))
                .font(EbbTheme.mono()).foregroundStyle(EbbTheme.muted).lineLimit(1).truncationMode(.middle).help(live.progress?.path ?? "")
        }.padding(20).background(EbbTheme.panel, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(EbbTheme.tide.opacity(0.3), lineWidth: 0.7))
    }
    private func elapsed(_ milliseconds: Int64) -> String {
        let seconds = max(0, milliseconds / 1000)
        if seconds >= 3600 { return String(format: "%lld:%02lld:%02lld", seconds / 3600, seconds / 60 % 60, seconds % 60) }
        return String(format: "%lld:%02lld", seconds / 60, seconds % 60)
    }
}
