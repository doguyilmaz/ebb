import SwiftUI

struct ScanControl: View {
    @ObservedObject var store: EbbStore
    @ObservedObject private var live: LiveScanState
    @State private var acknowledgedReceipt: String?
    @State private var previousReceipt: String?
    @State private var awaitingReceipt = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(store: EbbStore) { self.store = store; live = store.liveScan }

    private var title: String {
        if live.command == .stopping { return "Stopping…" }
        if store.scanRunning { return "Stop" }
        if live.command.isPending { return "Starting…" }
        if live.checkingSavedLocation { return "Checking…" }
        if store.savedLocationNeedsChoice { return "Location…" }
        return showsReceipt ? "Scanned" : "Scan"
    }

    private var showsReceipt: Bool {
        !live.command.isPending && !live.checkingSavedLocation && !store.savedLocationNeedsChoice &&
            (acknowledgedReceipt != nil || completedReceipt != nil)
    }

    private var completedReceipt: String? {
        guard awaitingReceipt, !store.scanRunning, !live.stopped,
              let receipt = store.status?.last?.time, receipt != previousReceipt else { return nil }
        return receipt
    }

    var body: some View {
        Button {
            Task {
                if store.scanRunning { await store.stopScan() }
                else { await store.scanCurrentLocation() }
            }
        } label: {
            ZStack {
                HStack(spacing: 7) {
                    if store.scanRunning {
                        Image(systemName: "stop.fill").font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(EbbTheme.warning)
                    } else if showsReceipt {
                        Image(systemName: "checkmark").font(.system(size: 10, weight: .semibold))
                    }
                    Text(title).font(.system(size: 13, weight: .semibold))
                }.id(title).transition(EbbMotion.swap(reduceMotion: reduceMotion))
            }.frame(width: 78, height: 20)
        }.buttonStyle(.bordered).controlSize(.regular)
            .disabled(live.command.isPending || (!store.scanRunning && (store.working || live.checkingSavedLocation)))
            .help(store.scanRunning ? "Stop this scan. Completed results stay available." : store.savedLocationNeedsChoice ? "Choose the location to scan · ⇧⌘R" : "Read every folder again · ⇧⌘R")
            .accessibilityLabel(store.scanRunning ? "Stop scan" : live.checkingSavedLocation ? "Checking scan location" :
                store.savedLocationNeedsChoice ? "Choose scan location" : "Start full scan")
            .onChange(of: live.command) { command in
                if case .starting = command { observeScan() }
                if command == .idle, !store.scanRunning, store.error != nil || live.notice != nil { awaitingReceipt = false }
            }
            .onChange(of: store.status?.last?.time) { _ in acknowledgeCompletion() }
            .onChange(of: store.scanRunning) { running in
                if running { observeScan() } else { acknowledgeCompletion() }
            }
            .onChange(of: live.stopped) { stopped in if stopped { awaitingReceipt = false; acknowledgedReceipt = nil } }
            .task(id: acknowledgedReceipt) {
                guard acknowledgedReceipt != nil else { return }
                // Acknowledgement stays visible briefly; the scan is already
                // complete and the button remains usable throughout.
                do { try await Task.sleep(nanoseconds: 1_600_000_000) }
                catch { return }
                acknowledgedReceipt = nil
            }
    }

    private func observeScan() {
        if !awaitingReceipt { previousReceipt = store.status?.last?.time }
        awaitingReceipt = true
        acknowledgedReceipt = nil
    }

    private func acknowledgeCompletion() {
        guard let receipt = completedReceipt else { return }
        acknowledgedReceipt = receipt
        awaitingReceipt = false
    }
}
