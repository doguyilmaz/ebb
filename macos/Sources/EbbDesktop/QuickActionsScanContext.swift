import SwiftUI

struct QuickActionsScanContext: View {
    let store: EbbStore
    let source: SavedScanSource
    let usesKeyboard: Bool
    let choose: (QuickActionDestination) -> Void
    @ObservedObject private var live: LiveScanState
    @FocusState private var focused: Bool

    init(store: EbbStore, source: SavedScanSource, usesKeyboard: Bool, choose: @escaping (QuickActionDestination) -> Void) {
        self.store = store
        self.source = source
        self.usesKeyboard = usesKeyboard
        self.choose = choose
        live = store.liveScan
    }

    private var needsLocation: Bool { source.scan == nil || store.savedLocationNeedsChoice }
    private var activeRoot: String? {
        if case .starting(_, let root) = live.command { return root }
        return store.status?.scan.root
    }

    private var reading: (title: String, detail: String, symbol: String, tint: Color) {
        if let activity = live.activityTitle(isRunning: store.scanRunning) {
            return (activity, activeRoot ?? "Reading the selected location", "waveform.path.ecg", EbbTheme.tide)
        }
        if live.checkingSavedLocation {
            return ("Checking scan location…", source.scan?.root ?? "Verifying access", "folder", EbbTheme.tide)
        }
        if let issue = store.currentSavedLocationIssue {
            return (issue.title, issue.root, "externaldrive.badge.exclamationmark", EbbTheme.warning)
        }
        if let notice = live.notice, notice.needsLocationChoice, store.savedLocationNeedsChoice || source.scan == nil {
            return (notice.title, notice.unavailableLocation ?? "Choose a disk or folder to try again.",
                    "externaldrive.badge.exclamationmark", EbbTheme.warning)
        }
        if let scan = source.scan {
            let title = live.stopped ? "Scan stopped · Last results kept" : "Last scanned location"
            return (title, scan.root, "internaldrive", EbbTheme.tide)
        }
        if live.stopped {
            return ("Scan stopped", "Choose a disk or folder to try again.", "externaldrive", EbbTheme.secondary)
        }
        return ("See what’s taking up space", "Start with a disk or folder.", "externaldrive", EbbTheme.tide)
    }

    var body: some View {
        let reading = reading
        let title = needsLocation ? "Choose a scan location…" : "Check for changes"
        let enabled = needsLocation ? SavedScanSource.scanActionAvailable(in: store) : source.canCheckChanges(in: store)
        HStack(spacing: 10) {
            Image(systemName: reading.symbol).font(.system(size: 16, weight: .medium))
                .foregroundStyle(reading.tint).frame(width: 34, height: 34)
                .background(reading.tint.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(reading.title).font(EbbTheme.body.weight(.semibold)).monospacedDigit()
                Text(reading.detail).font(EbbTheme.caption).foregroundStyle(EbbTheme.secondary)
            }
            .lineLimit(1).truncationMode(.middle)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
            .help(reading.detail)
            Button {
                choose(needsLocation ? .chooseScanLocation : .changes(source))
            } label: {
                Text(title).font(EbbTheme.caption.weight(.semibold))
                    .padding(.horizontal, 9).frame(height: 29)
                    .foregroundStyle(enabled ? EbbTheme.tide : EbbTheme.muted)
                    .background(enabled ? EbbTheme.selected : EbbTheme.raised, in: RoundedRectangle(cornerRadius: 7))
            }
            .buttonStyle(EbbSurfaceButtonStyle(cornerRadius: 7, focused: usesKeyboard && focused))
            .focused($focused).modifier(QuietFocusStyle())
            .fixedSize()
            .disabled(!enabled)
            .help(needsLocation ? "Review locations before starting a scan" : "Check changed folders in " + (source.scan?.root ?? "the last scan"))
        }
        .padding(.horizontal, 10)
        .frame(height: 56)
        .background(EbbTheme.paper, in: RoundedRectangle(cornerRadius: 10))
        .overlay { RoundedRectangle(cornerRadius: 10).strokeBorder(EbbTheme.line, lineWidth: 1).allowsHitTesting(false) }
    }
}
