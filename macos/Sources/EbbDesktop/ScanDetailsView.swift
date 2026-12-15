import EbbCore
import SwiftUI

struct ScanDetailsView: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    let root: String
    let chooseLocation: () -> Void

    init(store: EbbStore, root: String, chooseLocation: @escaping () -> Void) {
        self.store = store; live = store.liveScan; self.root = root; self.chooseLocation = chooseLocation
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            let preview = store.status?.last != nil && store.canPreviewScan && store.client != nil
            if !preview {
                Text(DiskFormat.locationName(root)).font(EbbTheme.title)
            }
            Text(root).lineLimit(preview ? 1 : 3).truncationMode(.middle).help(root).font(EbbTheme.mono).foregroundStyle(EbbTheme.muted).textSelection(.enabled)
            if !store.statusUnavailable && (store.scanRunning || live.command.isPending) {
                ScanMeter(progress: live.progress, stopping: live.command == .stopping)
                    .frame(height: 7).help("Estimated scan progress").accessibilityHidden(true)
            }
            if store.statusUnavailable {
                Text("Scan status unavailable").font(EbbTheme.heading)
                if store.status?.last != nil { Text("Showing your last saved scan.").foregroundStyle(EbbTheme.secondary) }
            } else if preview, let client = store.client {
                LiveFoldersView(client: client, root: root).id(ObjectIdentifier(client)).id(root)
                Text(live.progress?.path ?? root).font(EbbTheme.mono).foregroundStyle(EbbTheme.secondary)
                    .lineLimit(1).truncationMode(.middle)
            } else if store.scanRunning || live.command.isPending {
                Text(live.progress?.phase == "checking-changes" ? "Checking the macOS change history" : live.progress?.phase == "analyzing" ? "Finding files to review and saving your results" : "Reading files and folders")
                    .font(.system(size: 14, weight: .medium))
                if let progress = live.progress {
                    HStack(spacing: 18) {
                        Text("\(progress.files.formatted()) files")
                        Text("\(progress.dirs.formatted()) folders")
                        Text(DiskFormat.bytes(progress.bytes))
                    }.font(.system(size: 13)).monospacedDigit()
                    Text(progress.path).font(EbbTheme.mono).foregroundStyle(EbbTheme.muted).lineLimit(3).truncationMode(.middle)
                }
            } else if let notice = live.displayedNotice {
                let issue = store.currentSavedLocationIssue.flatMap { notice.unavailableLocation == $0.root ? $0 : nil }
                Text(notice.locationFailure?.title ?? issue?.title ?? notice.title).font(EbbTheme.heading)
                if let path = notice.unavailableLocation, path != root {
                    Text(path).font(EbbTheme.mono).foregroundStyle(EbbTheme.secondary)
                        .lineLimit(2).truncationMode(.middle).textSelection(.enabled).help(path)
                }
                Text(noticeDetail(notice: notice, issue: issue))
                    .font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                if notice.needsLocationChoice {
                    HStack(spacing: 10) {
                        if issue?.canRecheck == true,
                           store.engineCapabilities.contains("bound-scan-root-v1") {
                            SavedLocationRetryButton(live: live, recheck: store.recheckSavedLocation)
                        }
                        if issue?.failure == .remounted {
                            Button("Rescan this location") { Task { await store.rescanRemountedLocation() } }
                                .buttonStyle(EbbButtonStyle(tone: .primary))
                        }
                        Button("Choose a location…", action: chooseLocation)
                            .buttonStyle(EbbButtonStyle(tone: issue?.failure == .remounted ? .secondary : .primary))
                    }
                    .disabled(store.working || live.checkingSavedLocation)
                }
            } else if live.stopped {
                Text("Scan stopped").font(EbbTheme.heading)
                Text(store.status?.last == nil ? "Start a new scan when you are ready." : "Your previous completed scan is still available. The interrupted scan did not replace it.").font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            } else if let last = store.status?.last {
                let summary = ScanSummary(last)
                Text(summary.title).font(EbbTheme.heading)
                Text(summary.explanation).font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
                Text(scanMetadata(for: last, summary: summary)).font(.system(size: 12)).foregroundStyle(EbbTheme.muted)
                    .monospacedDigit().fixedSize(horizontal: false, vertical: true)
                if let readIssues = summary.readIssues {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Label("Couldn't read everything", systemImage: "exclamationmark.circle")
                                .font(EbbTheme.body.weight(.semibold)).foregroundStyle(EbbTheme.orange)
                            if let count = readIssues.count {
                                Spacer(minLength: 0)
                                Text(count).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).monospacedDigit()
                            }
                        }
                        Text(readIssues.explanation).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }.accessibilityElement(children: .combine)
                }
                if let onlineOnly = summary.onlineOnly {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Label("Online-only", systemImage: "icloud").font(EbbTheme.body.weight(.semibold))
                            Spacer(minLength: 0)
                            Text(onlineOnly.counts).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary).monospacedDigit()
                        }
                        Text(onlineOnly.explanation).font(.system(size: 13)).foregroundStyle(EbbTheme.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }.accessibilityElement(children: .combine)
                }
            } else {
                Text("See what uses local space. Scanning skips online-only items and removes nothing.")
                    .font(.system(size: 14)).fixedSize(horizontal: false, vertical: true)
            }
            if !store.statusUnavailable && !store.savedLocationNeedsChoice && !store.scanRunning && !live.command.isPending {
                Divider()
                let saved = store.status?.last
                let needsFullScan = saved?.rootIdentity != nil && !store.supportsBoundChangeChecks
                let showsOtherLocation = saved.map { $0.root != root } == true
                let action = needsFullScan ? "Scan saved location" : showsOtherLocation ? "Check saved location" : "Check for changes"
                Button(action) {
                    Task { await store.scanSavedLocation(full: needsFullScan) }
                }.disabled(store.working || saved == nil)
                Text(needsFullScan ? "Verifies the saved location and reads every accessible folder again."
                    : "Checks folders reported as changed by macOS. Reads the whole location when needed.")
                    .font(.system(size: 13)).foregroundStyle(EbbTheme.muted).fixedSize(horizontal: false, vertical: true)
            }
        }.padding(20).frame(width: 360).foregroundStyle(EbbTheme.ink).buttonStyle(.bordered)
    }

    private func noticeDetail(notice: ScanNotice, issue: SavedLocationIssue?) -> String {
        if let advice = issue?.recoveryAdvice { return advice }
        if case .changed = issue {
            return "A different disk or folder is at this path. Choose a location to start a new scan. Your saved scan is still available."
        }
        if notice.locationFailure == nil, issue?.canRecheck == true {
            return "Your saved scan is available. Reconnect this location and check its connection."
        }
        return notice.detail
    }

    private func scanMetadata(for last: Meta, summary: ScanSummary) -> String {
        var parts: [String] = []
        if last.scanned > 0 || last.onlineOnly != nil { parts.append("\(DiskFormat.bytes(last.scanned)) local disk use") }
        parts.append(summary.detail)
        if last.used > 0 || last.free > 0 { parts.append("\(DiskFormat.bytes(last.free)) free on disk") }
        return parts.joined(separator: " · ")
    }
}
