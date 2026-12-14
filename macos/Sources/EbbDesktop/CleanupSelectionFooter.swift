import EbbCore
import SwiftUI

struct CleanupSelectionFooter: View {
    @ObservedObject var store: EbbStore
    let selected: [FindingView]
    let scope: CleanupReviewScope
    let visibleIDs: Set<String>?
    let showsSelection: Bool
    let availability: CleanupReviewAvailability
    let hasRecordedSuggestions: Bool
    let toggleSelectionView: () -> Void

    var body: some View {
        let impact = CleanupSelectionImpact(selected)
        let hidden = visibleIDs.map { visible in selected.lazy.filter { !visible.contains($0.id) }.count }
        let cleanupOnly = !store.selectedPaths.isEmpty && !selected.isEmpty
        let reviewTitle = cleanupOnly ? "Review \(selected.count.formatted()) cleanup \(selected.count == 1 ? "item" : "items")…" :
            (hidden ?? selected.count) > 0 && selected.count > 1 ? "Review all \(selected.count.formatted())…" : "Review selected…"
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 10) {
                        Text(selected.isEmpty ? "Nothing selected" : "\(selected.count) selected · \(DiskFormat.bytes(impact.bytes))")
                            .font(.system(size: 14, weight: .semibold)).monospacedDigit().lineLimit(1)
                        if !store.selectedFindings.isEmpty {
                            Button("Clear") { store.selectedFindings.removeAll() }
                                .font(.system(size: 12)).buttonStyle(.borderless)
                                .accessibilityLabel("Clear cleanup selection").help("Clear the checked cleanup items, including those outside this filter")
                        }
                    }
                    HStack(spacing: 8) {
                        if showsSelection || !selected.isEmpty {
                            if hidden == nil { Text("Matching paths…").foregroundStyle(EbbTheme.muted) }
                            if let hidden, hidden > 0 { Text("\(hidden) outside filter").foregroundStyle(EbbTheme.muted) }
                            Button(showsSelection ? "Back to filters" : "Show selected", action: toggleSelectionView)
                                .buttonStyle(.borderless).foregroundStyle(EbbTheme.tide).fixedSize()
                        } else {
                            Text(availability.locationIssue == nil ? "Tick what you want to remove." : "Items from the saved scan")
                                .foregroundStyle(EbbTheme.muted)
                        }
                    }.font(.system(size: 12)).lineLimit(2)
                }.frame(maxWidth: .infinity, alignment: .leading)
                if let issue = availability.locationIssue {
                    recoveryActions(for: issue)
                } else if hasRecordedSuggestions && availability == .needsRead {
                    Button("Read again") {
                        Task {
                            guard store.section == .findings, !store.working,
                                  CleanupReviewAvailability(store: store) == .needsRead else { return }
                            await store.load(force: true)
                        }
                    }.buttonStyle(EbbButtonStyle(tone: .primary)).disabled(store.working)
                        .accessibilityIdentifier("cleanup.review.read-again")
                        .help(store.findingsState.read.error ?? "Read the current cleanup suggestions before preparing a review.")
                } else {
                    CleanupReviewButton(store: store, selection: CleanupReviewSelection(selected), scope: scope,
                                        title: hasRecordedSuggestions ? availability.waitingTitle ?? reviewTitle : reviewTitle,
                                        checkedIDs: store.selectedFindings)
                        .buttonStyle(EbbButtonStyle(tone: .primary)).disabled(availability != .available)
                }
            }
            if availability.locationIssue == nil {
                impactLabel(impact)
                    .frame(height: 28, alignment: .topLeading)
                    .opacity(selected.isEmpty ? 0 : 1)
                    .accessibilityHidden(selected.isEmpty)
                    .allowsHitTesting(!selected.isEmpty)
            }
        }.padding(.horizontal, 18).frame(height: CleanupWorkspaceMetrics.footerHeight)
    }

    private func impactLabel(_ impact: CleanupSelectionImpact) -> some View {
        let irreversible = impact.permanent + impact.tools > 0
        return Label(impact.caption, systemImage: irreversible ? "exclamationmark.triangle" : "list.bullet")
            .font(EbbTheme.caption.weight(.medium)).monospacedDigit().lineLimit(2)
            .foregroundStyle(irreversible ? EbbTheme.warning : EbbTheme.secondary)
            .help(impact.detail).accessibilityHint(impact.detail)
    }

    private func recoveryActions(for issue: SavedLocationIssue) -> some View {
        let canCheck = issue.canRecheck && store.engineCapabilities.contains("bound-scan-root-v1")
        let canRescan = issue.failure == .remounted
        return VStack(alignment: .trailing, spacing: 5) {
            if canCheck {
                SavedLocationRetryButton(live: store.liveScan) {
                    guard store.section == .findings, store.currentSavedLocationIssue == issue, !store.working else { return }
                    store.recheckSavedLocation()
                }.buttonStyle(EbbButtonStyle(tone: .primary))
                    .accessibilityIdentifier("cleanup.location.recheck")
            } else if canRescan {
                Button("Rescan location") {
                    Task {
                        guard store.section == .findings, store.currentSavedLocationIssue == issue, !store.working else { return }
                        await store.rescanRemountedLocation()
                    }
                }.buttonStyle(EbbButtonStyle(tone: .primary))
                    .accessibilityIdentifier("cleanup.location.rescan")
            }
            Button("Choose location…") {
                guard store.section == .findings, store.currentSavedLocationIssue == issue, !store.working else { return }
                store.showStoragePicker = true
            }.buttonStyle(EbbButtonStyle(tone: canCheck || canRescan ? .quiet : .primary))
                .accessibilityIdentifier("cleanup.location.choose")
        }.fixedSize().disabled(store.client == nil || store.working || issue.isChecking)
    }
}
